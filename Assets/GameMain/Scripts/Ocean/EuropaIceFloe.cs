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
    MeshFilter filter;
    MaterialPropertyBlock properties;
    internal MeshRenderer Surface { get; private set; }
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
        if (Surface) Surface.ResetBounds();
    }

    internal void UpdatePose(float time)
    {
        var mesh = filter.sharedMesh;
        if (!mesh) return;
        var anchor = transform;
        var scale = anchor.lossyScale;
        float size = Mathf.Max(Mathf.Abs(scale.x), Mathf.Max(Mathf.Abs(scale.y), Mathf.Abs(scale.z)));
        Radius = mesh.bounds.extents.magnitude * size;
        float t = time * 0.058f + phase;
        Position = anchor.position + new Vector3(0.64f * Mathf.Sin(t), 0, 0.42f * Mathf.Cos(t * 1.31f));
        var turn = Quaternion.Euler(0, 2.6f * Mathf.Sin(t * 0.73f), 0);
        properties.SetMatrix(Model, Matrix4x4.TRS(Position, turn * anchor.rotation, scale));
        properties.SetVector(Span, new Vector4(Mathf.Clamp(Radius * 0.39f, 1.2f, 5f),
            1f / (1f + Radius * 0.057f), phase, size));
        Surface.SetPropertyBlock(properties);
        // The CPU culler cannot see drift, wave tilt or snow displacement.
        Surface.bounds = new Bounds(Position, Vector3.one * (2f * (Radius + 1.5f)));
    }
}
