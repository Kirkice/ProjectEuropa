using UnityEngine;

/// <summary>管理宇航员预制体的骨骼和手型。步行显示全身，驾驶时仅显示第一人称双臂。</summary>
public sealed class EuropaSuit : MonoBehaviour
{
    // The FBX has a common bind orientation for all joints, with straight legs.
    const float Femur = .454f, Tibia = .354f;
    [Header("Suit renderers")]
    [SerializeField]
    SkinnedMeshRenderer body;
    [SerializeField]
    SkinnedMeshRenderer sleeves;
    [SerializeField]
    SkinnedMeshRenderer visor;
    [SerializeField]
    MeshRenderer optics;
    [SerializeField]
    Transform heat;

    [Header("Visor effects")]
    [SerializeField]
    Material wakeGlass;
    [SerializeField]
    ComputeShader condensation;

    internal Renderer Visor => visor;
    internal MeshRenderer Optics => optics;
    internal Material WakeGlass => wakeGlass;
    internal ComputeShader Condensation => condensation;
    internal Transform Heat => heat;
    internal Transform Model { get; private set; }
    internal Transform Chest { get; private set; }
    internal Quaternion Bind { get; private set; }

    Transform pelvis, helmet;
    Vector3 restHip;
    Leg left, right;
    int open, grip;

    sealed class Leg
    {
        public readonly Transform thigh, shin, boot;
        public Leg(Transform pelvis, string side)
        {
            thigh = pelvis.Find("Thigh" + side);
            shin = thigh.Find("Shin" + side);
            boot = shin.Find("Boot" + side);
        }
    }

    void Awake()
    {
        Model = body.transform.parent;
        pelvis = body.rootBone;
        Chest = pelvis.Find("Chest");
        helmet = Chest.Find("Helmet");
        Bind = pelvis.parent.localRotation;
        restHip = pelvis.localPosition;
        open = sleeves.sharedMesh.GetBlendShapeIndex("Open");
        grip = sleeves.sharedMesh.GetBlendShapeIndex("Grip");
    }

    void OnEnable()
    {
        left = new Leg(pelvis, ".L");
        right = new Leg(pelvis, ".R");
    }

    // The prefab root stays at the pilot's feet while the arms follow the eye or seat.
    internal void ShowArms(Vector3 position, Quaternion rotation, float handPose)
    {
        Model.SetPositionAndRotation(position, rotation);
        Show(false, handPose);
    }

    void Show(bool fullBody, float handPose)
    {
        if (!Model.gameObject.activeSelf)
            Model.gameObject.SetActive(true);
        if (body.enabled != fullBody)
        {
            body.enabled = visor.enabled = fullBody;
            if (fullBody)
                Model.SetLocalPositionAndRotation(Vector3.zero, Quaternion.identity);
            pelvis.localPosition = restHip;
            Chest.localRotation = Quaternion.identity;
        }
        sleeves.SetBlendShapeWeight(open, Mathf.Max(0, -handPose) * 100);
        sleeves.SetBlendShapeWeight(grip, Mathf.Max(0, handPose) * 100);
    }

    internal void Walk(float phase, float gait, float run, float breath)
    {
        Show(true, .15f + .35f * run);
        float transfer = Mathf.Sin(phase * 2 * Mathf.PI);
        float swing = Mathf.Cos(phase * 2 * Mathf.PI) * gait;
        float sway = -.025f * transfer * gait;
        float squat = .003f + gait * (.036f * (1 - transfer * transfer));
        pelvis.localPosition = restHip + Quaternion.Inverse(Bind) * new Vector3(sway, -squat, 0);
        Chest.rotation =
            transform.rotation * Quaternion.Euler(4 * gait + .6f * breath, -6 * swing, 2 * transfer * gait) * Bind;
        helmet.rotation = transform.rotation * Quaternion.Euler(gait, 1.8f * breath - swing, 0) * Bind;
        Step(left, -1, phase, sway, squat, gait);
        Step(right, 1, Mathf.Repeat(phase + .5f, 1), sway, squat, gait);
    }

    void Step(Leg leg, int side, float phase, float sway, float squat, float gait)
    {
        // Keep the planted boot moving back at ground speed; lift only on recovery.
        float flight = Mathf.Max(0, phase * 2 - 1);
        float lift = Mathf.Sin(Mathf.PI * flight) * gait;
        float stride = phase < .5f ? 1 - phase * 4 : Mathf.SmoothStep(-1, 1, flight);
        float z = .235f * stride * gait;
        float drop = Femur + Tibia - squat - .112f * lift;
        float vertical = Mathf.Sqrt(drop * drop + sway * sway);
        float roll = Mathf.Atan2(-sway, drop) * Mathf.Rad2Deg;
        float reach2 = vertical * vertical + z * z;
        float bend =
            Mathf.Acos(Mathf.Min(1, (reach2 + Femur * Femur - Tibia * Tibia) / (2 * Femur * Mathf.Sqrt(reach2)))) *
            Mathf.Rad2Deg;
        float knee =
            Mathf.Acos(Mathf.Clamp((reach2 - Femur * Femur - Tibia * Tibia) / (2 * Femur * Tibia), -1, 1)) *
            Mathf.Rad2Deg;
        float thigh = -Mathf.Atan2(z, vertical) * Mathf.Rad2Deg - bend;
        leg.thigh.rotation = transform.rotation * Quaternion.AngleAxis(roll, Vector3.forward) *
            Quaternion.Euler(thigh, 0, 0) * Bind;
        leg.shin.localRotation = Quaternion.Euler(knee, 0, 0);
        leg.boot.rotation = transform.rotation * Quaternion.Euler(lift * (20 - 28 * flight), side * 4, 0) * Bind;
    }
}
