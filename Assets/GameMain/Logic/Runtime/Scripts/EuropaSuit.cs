using UnityEngine;
using UnityEngine.Rendering;

public sealed class EuropaSuit : MonoBehaviour
{
    // FlightRig UV indices: pelvis, chest, helmet, then thigh, shin, boot,
    // upper arm and glove for each side. Joint positions below are in FBX metres.
    const int Pelvis = 0, Chest = 1, Helmet = 2, Left = 3, Right = 8;
    const float Hip = .833f, Ankle = .105f, Femur = .383f, Tibia = .358f;
    static readonly int Joints = Shader.PropertyToID("_Joints");
    readonly Matrix4x4[] bones = new Matrix4x4[13];
    Material material;

    public void Build(Shader shader, Texture2D paint, Texture2D weave)
    {
        var renderer = GetComponentInChildren<MeshRenderer>(true);
        material = new Material(shader) { name = "Europa EVA" };
        material.SetTexture("_Paint", paint);
        material.SetTexture("_Weave", weave);
        Pose(0, 0, 0);
        renderer.shadowCastingMode = ShadowCastingMode.On;
        renderer.localBounds = new Bounds(new Vector3(0, .9f, .12f), new Vector3(1.5f, 1.9f, 2.1f));
        renderer.sharedMaterial = material;
    }

    void OnDestroy() => Destroy(material);

    static Matrix4x4 Pivot(float x, float y, float z, float pitch, float yaw, float roll)
    {
        var origin = new Vector3(x, y, z);
        var rotation = Quaternion.Euler(pitch, yaw, roll);
        return Matrix4x4.TRS(origin - rotation * origin, rotation, Vector3.one);
    }

    public void Pose(float distance, float gait, float boarding)
    {
        float phase = Mathf.Repeat(distance / .94f, 1);
        float breath = Mathf.Sin(Time.time * 1.86f);
        float climb = Mathf.SmoothStep(0, 1, boarding);
        float walk = gait * (1 - climb);
        float swing = Mathf.Cos(phase * 2 * Mathf.PI) * walk;
        float transfer = Mathf.Sin(phase * 2 * Mathf.PI);
        float hipY = .827f + walk * (.035f * transfer * transfer - .032f) - .138f * climb;
        float hipX = -.025f * transfer * walk - .032f * climb;
        bones[Pelvis] = Matrix4x4.Translate(new Vector3(hipX, hipY - Hip, -.05f));
        bones[Chest] = bones[Pelvis] * Matrix4x4.Translate(new Vector3(0, .005f * breath, 0)) *
            Pivot(0, Hip, .04f, 1 + 5 * walk + 29 * climb + .6f * breath, -7 * swing, 2 * transfer * walk);
        bones[Helmet] = bones[Chest] * Pivot(0, 1.386f, .046f,
            -3 * walk - 15 * climb - .6f * breath, 5 * swing + 1.8f * breath, 0);
        Limb(Left, -1, phase, hipX, hipY, walk, climb, swing);
        Limb(Right, 1, Mathf.Repeat(phase + .5f, 1), hipX, hipY, walk, climb, swing);
        material.SetMatrixArray(Joints, bones);
    }

    void Limb(int index, int side, float phase, float hipX, float hipY, float walk, float climb, float swing)
    {
        // The planted sole moves back at ground speed. Solve two links toward
        // the ankle; the boot itself rolls only during the recovery stroke.
        float flight = Mathf.Max(0, phase * 2 - 1);
        float lift = Mathf.Sin(Mathf.PI * flight);
        float stride = phase < .5f ? 1 - phase * 4 : Mathf.SmoothStep(-1, 1, flight);
        float step = side > 0 ? climb : 0;
        float z = .235f * stride * walk + .29f * step;
        float drop = hipY - Ankle - .112f * lift * walk - .265f * step;
        float vertical = Mathf.Sqrt(drop * drop + hipX * hipX);
        float roll = Mathf.Atan2(-hipX, drop) * Mathf.Rad2Deg;
        float reach2 = vertical * vertical + z * z;
        float thighBend = Mathf.Acos(Mathf.Min(1, (reach2 + Femur * Femur - Tibia * Tibia) /
            (2 * Femur * Mathf.Sqrt(reach2)))) * Mathf.Rad2Deg;
        float knee = Mathf.Acos(Mathf.Clamp((reach2 - Femur * Femur - Tibia * Tibia) /
            (2 * Femur * Tibia), -1, 1)) * Mathf.Rad2Deg;
        float thigh = -Mathf.Atan2(z, vertical) * Mathf.Rad2Deg - thighBend;
        float x = side * .146f;
        bones[index] = bones[Pelvis] * Pivot(x, Hip, .04f, 0, 0, roll) * Pivot(x, Hip, .04f, thigh, 0, 0);
        // The source shin already angles back 15.2 degrees at rest.
        bones[index + 1] = bones[index] * Pivot(x, Hip - Femur, .04f, knee - 15.2f, 0, 0);
        Vector3 ankle = new Vector3(x, Ankle, -.054f);
        var boot = Quaternion.Euler(lift * walk * (20 - 28 * flight), side * 4, 0);
        bones[index + 2] = Matrix4x4.TRS(bones[index + 1].MultiplyPoint3x4(ankle) - boot * ankle, boot, Vector3.one);
        float reachArm = side > 0 ? 68 : 40;
        bones[index + 3] = bones[Chest] * Pivot(side * .232f, 1.32f, .01f,
            9 - side * swing * 26 - reachArm * climb, 0, side * (-6 + climb * 9));
        bones[index + 4] = bones[index + 3] * Pivot(side * .359f, 1.06f, -.015f,
            -18 - 13 * walk - climb * 49, -side * 9, -side * 8);
    }
}
