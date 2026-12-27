using UnityEngine;
using UnityEngine.UI;

/// <summary>Every instrument uses the same material. Parameters travel with the quad, not per-renderer material clones.</summary>
[RequireComponent(typeof(CanvasRenderer))]
public sealed class HudGraphic : Graphic
{
    // Serialized in the prefabs and passed to HudInstruments via TEXCOORD1.z.
    public enum Shape
    {
        ReadoutShade, Thermal, Move, Locator, Arrow, System, BeaconShade,
        Look, Descend, Skip, Board, Camera, Exit, Brake, Resume, Warning
    }
    [SerializeField] HudTheme theme;
    [SerializeField] Shape shape;
    [SerializeField, Range(0, 1)] float level = 1;
    float trail;

    public override Material material
    {
        get => theme ? theme.instruments : base.material;
        set => base.material = value;
    }

    internal void SetDisplay(Shape symbol, float value, float trailing = 0)
    {
        if (shape == symbol && level == value && trail == trailing) return;
        shape = symbol;
        level = value;
        trail = trailing;
        SetVerticesDirty();
    }

    protected override void OnPopulateMesh(VertexHelper mesh)
    {
        mesh.Clear();
        Rect r = rectTransform.rect;
        UIVertex v = UIVertex.simpleVert;
        v.color = color;
        v.uv1 = new Vector4(r.width, r.height, (float)shape, level);
        Color back = theme.plate;
        v.uv2 = new Vector4(back.r, back.g, back.b, trail);
        for (int i = 0; i < 4; i++)
        {
            float u = i >= 2 ? 1 : 0;
            float w = i == 1 || i == 2 ? 1 : 0;
            v.position = new Vector3(r.x + r.width * u, r.y + r.height * w);
            v.uv0 = new Vector4(u, w, 0, 0);
            mesh.AddVert(v);
        }
        mesh.AddTriangle(0, 1, 2);
        mesh.AddTriangle(2, 3, 0);
    }
}
