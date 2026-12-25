using UnityEngine;

/// <summary>将车体和脚底位置写入冰面属性块，给自定义前向着色器提供接触阴影。</summary>
[ExecuteAlways]
public sealed class EuropaIceContact : MonoBehaviour
{
    [SerializeField]
    Renderer ground;
    [SerializeField]
    Transform rover;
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
        UpdatePose();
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
