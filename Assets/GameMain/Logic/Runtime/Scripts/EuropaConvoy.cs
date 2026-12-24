using UnityEngine;

// Axle group centres in metres. The chassis and trailers share rigid part IDs in COLOR.g.
internal sealed class EuropaConvoy
{
    const float FirstGap = 3.97f, Gap = 3.422f, Radius = .331f;
    readonly MeshCollider ice;
    readonly Transform tractor;
    readonly Renderer body, ground;
    readonly MaterialPropertyBlock rig = new(), shade = new();
    readonly Pose[] cars = new Pose[3], next = new Pose[3];
    readonly int[] shadows = { Shader.PropertyToID("_Tractor"), Shader.PropertyToID("_Lab"), Shader.PropertyToID("_Cargo") };
    // One simulation metre in terrain units, derived from the authored wheel radius.
    public float Scale { get; }
    float roll;
    public float Speed { get; private set; }
    public bool Blocked { get; private set; }

    public EuropaConvoy(Transform rover, MeshCollider surface)
    {
        tractor = rover;
        Scale = rover.lossyScale.x * .48f / Radius;
        shade.SetFloat("_ConvoyInverseScale", 1f / Scale);
        shade.SetMatrix("_ArrivalPose", rover.worldToLocalMatrix);
        ice = surface;
        body = rover.GetComponent<Renderer>();
        ground = surface.GetComponent<Renderer>();
        // HDRP's per-draw bounds are not guaranteed on the non-batched property-block path.
        Bounds bounds = ground.bounds;
        shade.SetVector("_IceBounds", new Vector4(bounds.min.x, bounds.min.z, bounds.max.x, bounds.max.z));
        body.localBounds = new Bounds(new Vector3(0, 1.8f, -4), new Vector3(28, 16, 22));
        for (int i = 0; i < 3; i++)
            cars[i] = new Pose(rover.position - rover.forward * Offset(i), rover.rotation);
        Apply();
    }

    float Offset(int i) => i == 0 ? 0 : (FirstGap + (i - 1) * Gap) * Scale;

    public bool Ground(Vector3 p, out Vector3 point)
    {
        bool hit = ice.Raycast(new Ray(p + Vector3.up * 2, Vector3.down), out var contact, 4);
        point = contact.point;
        return hit && contact.normal.y > .72f;
    }

    public bool Occupied(Vector3 p)
    {
        for (int i = 0; i < 3; i++)
        {
            Vector3 local = Quaternion.Inverse(cars[i].rotation) * (p - cars[i].position) / Scale;
            if (Mathf.Abs(local.x) < 1.68f && Mathf.Abs(local.z) < (i == 0 ? 2.45f : 1.96f)) return true;
        }
        return false;
    }

    // Fit a support plane to the wheels; reject cliff crossings before committing any module.
    bool Fit(int i, Vector3 center, Vector3 forward)
    {
        Vector3 right = Vector3.Cross(Vector3.up, forward);
        float front = i == 0 ? 1.807f : 1.262f, back = i == 0 ? -1.436f : -1.259f;
        Vector3 a = center + forward * (front * Scale), b = center + forward * (back * Scale);
        Vector3 halfWidth = right * Scale;
        if (!Ground(a - halfWidth, out var fl) || !Ground(a + halfWidth, out var fr) ||
            !Ground(b - halfWidth, out var bl) || !Ground(b + halfWidth, out var br) ||
            !Ground(center - halfWidth, out var ml) || !Ground(center + halfWidth, out var mr)) return false;
        float slope = ((fl.y + fr.y) - (bl.y + br.y)) * .5f / ((front - back) * Scale);
        float rise = (fr.y - fl.y + br.y - bl.y) * .25f;
        float bank = rise / Scale;
        float height = (fl.y + fr.y) * .5f - front * Scale * slope;
        if (Mathf.Abs(height - cars[i].position.y) > .33f * Scale || Mathf.Abs(bank) > .46f || Mathf.Abs(slope) > .52f ||
            Mathf.Abs(fr.y - fl.y - 2 * rise) > .35f * Scale || Mathf.Abs(ml.y - height + rise) > .29f * Scale ||
            Mathf.Abs(mr.y - height - rise) > .29f * Scale) return false;
        center.y = height - .025f * Scale;
        forward.y = slope;
        right.y = bank;
        next[i] = new Pose(center, Quaternion.LookRotation(forward, Vector3.Cross(forward, right)));
        return true;
    }

    public void Drive(float throttle, float steer, bool brake, float dt)
    {
        float target = brake ? 0 : throttle * (throttle < 0 ? 3 : 10);
        float rate = brake ? 9 : throttle == 0 ? 2.4f : Speed * throttle < 0 ? 6 : 3.6f;
        Speed = Mathf.MoveTowards(Speed, target, dt * rate);
        Blocked = false;
        if (Speed == 0) return;
        int steps = Mathf.CeilToInt(Mathf.Abs(Speed) * dt / .12f);
        float travel = Speed * dt / steps;
        for (int step = 0; step < steps; step++)
        {
            if (!Advance(travel, steer))
            {
                Speed = 0;
                Blocked = true;
                break;
            }
            next.CopyTo(cars, 0);
            roll = (roll + travel / Radius) % (Mathf.PI * 2);
        }
        Apply();
    }

    bool Advance(float travel, float steer)
    {
        Vector3 forward = Quaternion.Euler(0, tractor.eulerAngles.y + travel * steer * 7, 0) * Vector3.forward;
        if (!Fit(0, tractor.position + forward * (travel * Scale), forward)) return false;
        for (int i = 1; i < 3; i++)
        {
            Pose lead = next[i - 1];
            Vector3 hitch = lead.position - lead.forward * ((i == 1 ? FirstGap - Gap / 2 : Gap / 2) * Scale);
            Vector3 axis = Vector3.ProjectOnPlane(hitch - cars[i].position, Vector3.up).normalized;
            // Limit articulation in reverse so the drawbar cannot fold into the body.
            float angle = Mathf.Clamp(Vector3.SignedAngle(lead.forward, axis, Vector3.up), -32, 32);
            axis = Quaternion.AngleAxis(angle, Vector3.up) * Vector3.ProjectOnPlane(lead.forward, Vector3.up).normalized;
            if (!Fit(i, hitch - axis * (Gap / 2 * Scale), axis)) return false;
        }
        return true;
    }

    void Apply()
    {
        tractor.SetPositionAndRotation(cars[0].position, cars[0].rotation);
        for (int i = 0; i < 3; i++)
        {
            Pose car = cars[i];
            shade.SetVector(shadows[i], new Vector4(car.position.x, car.position.z, car.forward.x, car.forward.z));
            if (i == 0) continue;
            Vector3 origin = car.position + car.forward * Offset(i);
            Matrix4x4 delta = tractor.worldToLocalMatrix * Matrix4x4.TRS(origin, car.rotation, tractor.lossyScale);
            rig.SetMatrix(i == 1 ? "_LabPose" : "_CargoPose", delta);
        }
        rig.SetVector("_Roll", new Vector4(Mathf.Sin(roll), Mathf.Cos(roll), 1, 0));
        body.SetPropertyBlock(rig);
        ground.SetPropertyBlock(shade);
    }

    // The sealed walkable passage is rigid in tractor space. Articulated
    // trailer skins can cross it after a turn; keep only their shadow pass.
    public void SetInsidePassage(bool inside)
    {
        Vector4 state = rig.GetVector("_Roll");
        state.w = inside ? 1 : 0;
        rig.SetVector("_Roll",state);
        body.SetPropertyBlock(rig);
    }

    public void Footprint(Vector3 feet, bool visible)
    {
        shade.SetVector("_EVA", new Vector4(feet.x, feet.z, visible ? 1 : 0, 0));
        ground.SetPropertyBlock(shade);
    }
}
