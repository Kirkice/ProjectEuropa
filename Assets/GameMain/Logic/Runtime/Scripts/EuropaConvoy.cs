using UnityEngine;

// Axle group centres in simulation metres.
internal sealed class EuropaConvoy
{
    const float FirstGap = 3.97f, Gap = 3.422f, Radius = .331f;
    internal const float MaxSpeed = 6f;
    const float ReverseSpeed = 1.8f;
    readonly MeshCollider ice;
    readonly Bounds travelArea;
    readonly Transform tractor;
    readonly Transform[] trailers, axles;
    readonly EuropaIceContact contact;
    readonly Pose[] cars = new Pose[3], next = new Pose[3];
    // One simulation metre in terrain units, derived from the authored wheel radius.
    internal static float WorldScale(Transform rover) => rover.lossyScale.x * .48f / Radius;
    public float Scale { get; }
    float roll;
    public float Speed { get; private set; }
    public bool Blocked { get; private set; }

    public EuropaConvoy(Transform rover, MeshCollider surface, Transform[] trailers, Transform[] axles)
    {
        tractor = rover;
        this.trailers = trailers;
        this.axles = axles;
        Scale = WorldScale(rover);
        contact = rover.GetComponent<EuropaIceContact>();
        ice = surface;
        // Stop before the visual skirt where the solid sheet fades into the horizon.
        travelArea = ice.bounds;
        travelArea.Expand(new Vector3(-88, 0, -88));
        for (int i = 0; i < 3; i++)
            cars[i] = new Pose(rover.position - rover.forward * Offset(i), rover.rotation);
        Apply();
    }

    float Offset(int i) => i == 0 ? 0 : (FirstGap + (i - 1) * Gap) * Scale;

    public bool Ground(Vector3 p, out Vector3 point)
    {
        if (p.x < travelArea.min.x || p.x > travelArea.max.x ||
            p.z < travelArea.min.z || p.z > travelArea.max.z)
        {
            point = default;
            return false;
        }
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
        float target = brake ? 0 : throttle * (throttle < 0 ? ReverseSpeed : MaxSpeed);
        float rate = brake ? 5.4f : throttle == 0 ? 1.44f : Speed * throttle < 0 ? 3.6f : 2.16f;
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
        for (int i = 1; i < cars.Length; i++)
            trailers[i-1].SetPositionAndRotation(cars[i].position, cars[i].rotation);
        Quaternion spin = Quaternion.AngleAxis(roll * Mathf.Rad2Deg, Vector3.right);
        foreach (var axle in axles) axle.localRotation = spin;
        contact.UpdatePose();
    }

    public void Footprint(Vector3 feet, bool visible) => contact.Footprint(feet, visible);
}
