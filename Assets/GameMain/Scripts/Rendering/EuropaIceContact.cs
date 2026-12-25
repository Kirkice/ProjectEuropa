using UnityEngine;

/// <summary>给冰面提供着陆器、车体和脚底的接触阴影，不修改共享材质。</summary>
[ExecuteAlways]
public sealed class EuropaIceContact : MonoBehaviour
{
    [SerializeField]
    Renderer ground;
    [SerializeField]
    Transform rover;
    [SerializeField]
    Transform lander;
    static readonly int LanderPose = Shader.PropertyToID("_LanderPose");
    Vector3 lastPosition;
    MaterialPropertyBlock shade;

    void OnEnable()
    {
        if (!ground || !rover)
            return;
        shade ??= new MaterialPropertyBlock();
        ground.GetPropertyBlock(shade);
        shade.SetVector("_EVA", Vector4.zero);
        BindSurface();
    }

    void OnDisable()
    {
        if (ground)
            ground.SetPropertyBlock(null);
    }

    void BindSurface()
    {
        shade.SetFloat("_RoverInverseScale", 1f / MarsRoverDrive.Scale);
        shade.SetMatrix("_ArrivalPose", Matrix4x4.Scale(Vector3.one / .04f) * rover.worldToLocalMatrix);
        Bounds b = ground.bounds;
        shade.SetVector("_IceBounds", new Vector4(b.min.x, b.min.z, b.max.x, b.max.z));
        if (lander)
            SetLanderPose();
        UpdatePose();
    }

    // Timeline 在动画阶段更新船体；停泊后无需继续上传属性块。
    void LateUpdate()
    {
        if (!lander || lander.position == lastPosition)
            return;
        SetLanderPose();
        ground.SetPropertyBlock(shade);
    }

    void SetLanderPose()
    {
        lastPosition = lander.position;
        shade.SetVector(LanderPose,
            new Vector4(lastPosition.x, lastPosition.y, lastPosition.z, lander.lossyScale.x * 21f));
    }

#if UNITY_EDITOR
    // Edit mode updates only when the scene changes. Never move the arrival tracks in play mode.
    void Update()
    {
        if (!Application.IsPlaying(gameObject) && ground && rover)
            BindSurface();
    }
#endif

    static Vector4 PoseXZ(Transform t)
    {
        Vector3 p = t.position, f = t.forward;
        return new Vector4(p.x, p.z, f.x, f.z);
    }

    internal void UpdatePose()
    {
        shade.SetVector("_Rover", PoseXZ(rover));
        ground.SetPropertyBlock(shade);
    }

    internal void Footprint(Vector3 feet, bool visible)
    {
        shade.SetVector("_EVA", new Vector4(feet.x, feet.z, visible ? 1 : 0, 0));
        ground.SetPropertyBlock(shade);
    }
}
