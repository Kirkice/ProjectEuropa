using UnityEngine;

/// <summary>采样六轮接地点，处理底盘姿态、障碍检测、行驶速度和辅助电池。</summary>
public sealed class MarsRoverDrive : MonoBehaviour
{
    // Terrain units per simulation metre. Keep walking and driving speeds independent of the mesh import scale.
    internal const float Scale = .07734f, MaxSpeed = 6f;
    const float ReverseSpeed = 1.8f, TurnRate = 14f;
    internal int SiteMask { get; private set; }
    [SerializeField] Transform[] wheels; // front, middle, rear; left then right
    [SerializeField]
    GameObject exterior;
    [SerializeField]
    BoxCollider hull;
    MeshCollider ice;
    Bounds travelArea;
    EuropaIceContact contact;
    float roll, radius, halfTrack, front, middle, rear;
    internal float Speed { get; private set; }
    internal bool Blocked { get; private set; }
    internal float CabinTemperature { get; private set; } = 8f;
    internal float Charge { get; private set; } = 1f;
    internal void SetExterior(bool visible) => exterior.SetActive(visible);

    internal void Initialize(MeshCollider surface, EuropaIceContact shadows)
    {
        ice = surface;
        SiteMask = LayerMask.GetMask("EuropaSite");
        contact = shadows;
        travelArea = ice.bounds;
        travelArea.Expand(new Vector3(-88, 0, -88));
        radius = wheels[0].localPosition.y;
        halfTrack = Mathf.Abs(wheels[0].localPosition.x);
        front = wheels[0].localPosition.z;
        middle = wheels[2].localPosition.z;
        rear = wheels[4].localPosition.z;
        Fit(transform.position, transform.eulerAngles.y);
        contact.UpdatePose();
    }

    internal bool Ground(Vector3 p, out Vector3 point)
    {
        if (p.x < travelArea.min.x || p.x > travelArea.max.x || p.z < travelArea.min.z || p.z > travelArea.max.z)
        {
            point = default;
            return false;
        }
        bool hit = ice.Raycast(new Ray(p + Vector3.up * 2, Vector3.down), out var support, 4);
        point = support.point;
        return hit && support.normal.y > .72f;
    }

    internal bool Occupied(Vector3 p)
    {
        var local = transform.InverseTransformPoint(p) - hull.center;
        var half = hull.size * .5f;
        return (Mathf.Abs(local.x) < half.x + .018f && Mathf.Abs(local.z) < half.z + .018f) ||
            Physics.CheckSphere(p + Vector3.up * .025f, .025f, SiteMask, QueryTriggerInteraction.Ignore);
    }

    // 先校验所有轮胎和底盘净空，再一次性提交姿态。失败时保持上一个安全位置。
    bool Fit(Vector3 center, float heading)
    {
        var forward = Quaternion.Euler(0, heading, 0) * Vector3.forward;
        var right = Vector3.Cross(Vector3.up, forward);
        var edge = right * halfTrack;
        Vector3 a = center + forward * front, b = center + forward * rear, m = center + forward * middle;
        if (!Ground(a - edge, out var fl) || !Ground(a + edge, out var fr) || !Ground(b - edge, out var bl) ||
            !Ground(b + edge, out var br) || !Ground(m - edge, out var ml) || !Ground(m + edge, out var mr))
            return false;
        float slope = ((fl.y + fr.y) - (bl.y + br.y)) * .5f / (front - rear);
        float rise = (fr.y - fl.y + br.y - bl.y) * .25f;
        float bank = rise / halfTrack;
        float height = (fl.y + fr.y) * .5f - front * slope;
        float mid = height + middle * slope;
        if (Mathf.Abs(height - center.y) > .33f * Scale || Mathf.Abs(bank) > .46f || Mathf.Abs(slope) > .52f ||
            Mathf.Abs(fr.y - fl.y - 2 * rise) > radius || Mathf.Abs(ml.y - mid + rise) > radius * .65f ||
            Mathf.Abs(mr.y - mid - rise) > radius * .65f)
            return false;
        center.y = height - .0006f;
        forward.y = slope;
        right.y = bank;
        var rotation = Quaternion.LookRotation(forward, Vector3.Cross(forward, right));
        if (Physics.CheckBox(center + rotation * hull.center, hull.size * .5f, rotation, SiteMask,
                QueryTriggerInteraction.Ignore))
            return false;
        transform.SetPositionAndRotation(center, rotation);
        return true;
    }

    internal void Drive(float throttle, float steer, bool brake, float dt)
    {
        float target = brake ? 0 : throttle * (throttle < 0 ? ReverseSpeed : MaxSpeed);
        float rate = brake ? 5.4f : throttle == 0 ? 1.44f : Speed * throttle < 0 ? 3.6f : 2.16f;
        Speed = Mathf.MoveTowards(Speed, target, dt * rate);
        Blocked = false;
        // 限制单次采样的行进距离，避免低帧率时跳过狭窄裂缝。
        int steps = Mathf.CeilToInt(Mathf.Abs(Speed) * dt / .12f);
        if (steps > 0)
        {
            float travel = Speed * dt / steps;
            for (int i = 0; i < steps; i++)
            {
                float yaw = transform.eulerAngles.y + travel * steer * TurnRate;
                if (!Fit(transform.position + transform.forward * (travel * Scale), yaw))
                {
                    Speed = 0;
                    Blocked = true;
                    break;
                }
                roll = (roll + travel * Scale / radius) % (2 * Mathf.PI);
            }
            contact.UpdatePose();
        }
        // Auxiliary pack: the generator replenishes it at rest. Heating tapers at the thermostat set point.
        float heating = Mathf.Clamp01((22f - CabinTemperature) / 3f) * Mathf.Clamp01(Charge * 10f);
        float load = Mathf.Abs(Speed) / MaxSpeed;
        CabinTemperature += (heating * .85f - (CabinTemperature - 8f) * .004f) * dt;
        float supply = Speed == 0 ? .004f : -.0015f * load;
        Charge = Mathf.Clamp01(Charge + (supply - heating * .0008f) * dt);
        var spin = Quaternion.AngleAxis(roll * Mathf.Rad2Deg, Vector3.right);
        var turn = Quaternion.AngleAxis(steer * 22, Vector3.up) * spin;
        for (int i = 0; i < wheels.Length; i++)
            wheels[i].localRotation = i < 2 ? turn : spin;
    }
}
