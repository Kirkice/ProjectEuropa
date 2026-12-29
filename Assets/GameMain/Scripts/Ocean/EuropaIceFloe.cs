using System.Collections.Generic;
using UnityEngine;

/// <summary>The authored transform is the anchor; the shader adds wave motion.</summary>
[ExecuteAlways, DisallowMultipleComponent]
[RequireComponent(typeof(MeshRenderer), typeof(MeshFilter))]
public sealed class EuropaIceFloe : MonoBehaviour
{
    internal static readonly List<EuropaIceFloe> Active = new();
    static readonly int Model = Shader.PropertyToID("_FloeModel");
    static readonly int Span = Shader.PropertyToID("_FloeSpan");

    [SerializeField] float phase;
    [SerializeField] bool anchored;
    MeshFilter filter;
    MaterialPropertyBlock properties;
    internal MeshRenderer Surface { get; private set; }
    internal bool Anchored => anchored;
    internal float Radius { get; private set; }
    internal Vector3 Position { get; private set; }

    void OnEnable()
    {
        Surface = GetComponent<MeshRenderer>();
        filter = GetComponent<MeshFilter>();
        properties ??= new MaterialPropertyBlock();
        UpdatePose(0);
        Active.Add(this);
    }

    void OnDisable()
    {
        Active.Remove(this);
        if (!Surface) return;
        Surface.ResetLocalBounds();
        Surface.ResetBounds();
    }

    internal void UpdatePose(float time)
    {
        var mesh = filter.sharedMesh;
        if (!mesh) return;
        var anchor = transform;
        var scale = anchor.lossyScale;
        float size = Mathf.Max(Mathf.Abs(scale.x), Mathf.Max(Mathf.Abs(scale.y), Mathf.Abs(scale.z)));
        Radius = mesh.bounds.extents.magnitude * size;
        Position = anchor.position;
        var rotation = anchor.rotation;
        if (!anchored)
        {
            float t = time * 0.058f + phase;
            Position += new Vector3(0.64f * Mathf.Sin(t), 0, 0.42f * Mathf.Cos(t * 1.31f));
            rotation = Quaternion.Euler(0, 2.6f * Mathf.Sin(t * 0.73f), 0) * rotation;
        }
        properties.SetMatrix(Model, Matrix4x4.TRS(Position, rotation, scale));
        properties.SetVector(Span, new Vector4(Mathf.Clamp(Radius * 0.39f, 1.2f, 5f),
            anchored ? 0f : 1f / (1f + Radius * 0.057f), phase, size));
        Surface.SetPropertyBlock(properties);
        if (anchored)
        {
            // Keep the long rift's culling box tight, allowing for shader snow.
            var bounds = mesh.bounds;
            bounds.Expand(Vector3.up * 2f);
            Surface.localBounds = bounds;
            return;
        }
        // The CPU culler cannot see drift, wave tilt or snow displacement.
        Surface.bounds = new Bounds(Position, Vector3.one * (2f * (Radius + 1.5f)));
    }
}
