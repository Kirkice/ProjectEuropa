using UnityEngine;

// The ice is a custom forward pass, so screen-space contact shadows alone cannot ground the tyres.
[ExecuteAlways]
public sealed class EuropaIceContact : MonoBehaviour
{
    [SerializeField] Renderer ground;
    [SerializeField] Transform lab, cargo;
    MaterialPropertyBlock shade;

    void OnEnable()
    {
        if (!ground) return;
        shade ??= new MaterialPropertyBlock();
        ground.GetPropertyBlock(shade);
        shade.SetVector("_EVA", Vector4.zero);
        BindSurface();
    }

    void OnDisable()
    {
        if (ground) ground.SetPropertyBlock(null);
    }

    void BindSurface()
    {
        shade.SetFloat("_ConvoyInverseScale", 1f / EuropaConvoy.WorldScale(transform));
        shade.SetMatrix("_ArrivalPose", transform.worldToLocalMatrix);
        Bounds b = ground.bounds;
        shade.SetVector("_IceBounds", new Vector4(b.min.x, b.min.z, b.max.x, b.max.z));
        UpdatePose();
    }

#if UNITY_EDITOR
    // Edit mode updates only when the scene changes. Never move the arrival tracks in play mode.
    void Update()
    {
        if (!Application.IsPlaying(gameObject) && ground && lab && cargo) BindSurface();
    }
#endif

    static Vector4 PoseXZ(Transform t)
    {
        Vector3 p = t.position, f = t.forward;
        return new Vector4(p.x, p.z, f.x, f.z);
    }

    internal void UpdatePose()
    {
        shade.SetVector("_Tractor", PoseXZ(transform));
        shade.SetVector("_Lab", PoseXZ(lab));
        shade.SetVector("_Cargo", PoseXZ(cargo));
        ground.SetPropertyBlock(shade);
    }

    internal void Footprint(Vector3 feet, bool visible)
    {
        shade.SetVector("_EVA", new Vector4(feet.x, feet.z, visible ? 1 : 0, 0));
        ground.SetPropertyBlock(shade);
    }
}
