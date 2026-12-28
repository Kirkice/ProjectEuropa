using System;
using System.Collections.Generic;
using UnityEngine;

// Static emitters and root shadows share a tile list. No per-frame light selection,
// no nearest-light popping, and no projected glow through the roof of a cavern.
internal sealed class EuropaReefLightGrid : IDisposable
{
    const int Side = 80;
    const float Cell = 8f;
    const float Half = Side * Cell / 2;
    static readonly int Layout = Shader.PropertyToID("_ReefLayout");
    static readonly int Grid = Shader.PropertyToID("_ReefGrid");
    GraphicsBuffer buffer;
    List<Vector4>[] cells = new List<Vector4>[Side * Side];

    static int Index(float v) => Mathf.Clamp(Mathf.FloorToInt((v + Half) / Cell), 0, Side - 1);

    public void Add(Vector3 root, Vector3 normal, float radius, Vector3 light, Vector3 color, float range)
    {
        int left = Index(Mathf.Min(root.x - radius, light.x - range));
        int right = Index(Mathf.Max(root.x + radius, light.x + range));
        int bottom = Index(Mathf.Min(root.z - radius, light.z - range));
        int top = Index(Mathf.Max(root.z + radius, light.z + range));
        for (int z = bottom; z <= top; z++)
        for (int x = left; x <= right; x++)
        {
            var list = cells[z * Side + x] ??= new List<Vector4>();
            list.Add(new Vector4(root.x,root.y,root.z,radius));
            list.Add(normal);
            list.Add(new Vector4(light.x,light.y,light.z,range > 0 ? 1f / (range * range) : 0));
            list.Add(color);
        }
    }

    public void Upload()
    {
        int length = cells.Length;
        foreach (var list in cells) length += list?.Count ?? 0;
        var data = new Vector4[length];
        int cursor = cells.Length;
        for (int i = 0; i < cells.Length; i++)
        {
            if (cells[i] == null) continue;
            int begin = cursor;
            cells[i].CopyTo(data, cursor);
            cursor += cells[i].Count;
            data[i] = new Vector4(begin, cursor, 0, 0);
        }
        cells = null;
        buffer = new GraphicsBuffer(GraphicsBuffer.Target.Structured, length, 16);
        buffer.SetData(data);
        Shader.SetGlobalBuffer(Grid, buffer);
        Shader.SetGlobalVector(Layout, new Vector4(1f / Cell, Side, -Half, -Half));
    }

    public void Dispose()
    {
        Shader.SetGlobalVector(Layout, Vector4.zero);
        Shader.SetGlobalBuffer(Grid, (GraphicsBuffer)null);
        buffer?.Dispose();
    }
}
