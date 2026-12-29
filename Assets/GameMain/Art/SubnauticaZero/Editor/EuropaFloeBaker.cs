using System;
using System.Collections.Generic;
using System.IO;
using UnityEditor;
using UnityEngine;

// Keep the original prefab GUIDs, UV islands and disconnected pieces of each cluster.
// Each coarser LOD indexes a subset of the same rounded surface.
internal static class EuropaFloeBaker
{
    const string Source = "SourceArt/IceFloes/ice_floating_01_";
    const string Destination = "Assets/GameMain/Art/Environment/Ice/Floes/IceFloe";

    [MenuItem("Tools/Europa/Rebuild Ice Floe Meshes")]
    internal static void Rebuild()
    {
        foreach (string shape in new[] { "SingleA", "SingleB", "SingleC", "ClusterA", "ClusterB", "ClusterC", "ClusterD" })
        {
            string file = Source + (shape[..^1] + "_" + shape[^1]).ToLowerInvariant() + ".bytes";
            var mesh = AssetDatabase.LoadAssetAtPath<Mesh>(Destination + shape + ".asset");
            Bake(file, mesh, shape.StartsWith("Single", StringComparison.Ordinal) ? 3 : 2);
            EditorUtility.SetDirty(mesh);
            AssetDatabase.SaveAssetIfDirty(mesh);
        }
    }

    static void Bake(string file, Mesh mesh, int passes)
    {
        using var reader = new BinaryReader(File.OpenRead(file));
        int vertices = reader.ReadInt32();
        int indices = reader.ReadInt32();
        int finest = indices << (2 * passes);
        var points = new List<Vector3>(finest / 5);
        var uv = new List<Vector2>(points.Capacity);
        for (int i = 0; i < vertices; i++)
            points.Add(new Vector3(reader.ReadSingle(), reader.ReadSingle(), reader.ReadSingle()));
        reader.BaseStream.Seek(vertices * 3 * sizeof(float), SeekOrigin.Current); // normals rebuilt after subdivision
        for (int i = 0; i < vertices; i++)
            uv.Add(new Vector2(reader.ReadSingle(), reader.ReadSingle()));

        // Fill the shared index buffer backwards, retaining each parent triangle.
        var triangles = new int[(4 * finest - indices) / 3];
        int start = triangles.Length - indices;
        for (int i = start; i < triangles.Length; i++) triangles[i] = reader.ReadInt32();
        var lods = new MeshLodRange[passes + 1];
        for (int level = passes; level >= 0; level--)
        {
            lods[level] = new MeshLodRange { indexStart = (uint)start, indexCount = (uint)indices };
            if (level == 0) break;
            Subdivide(points, uv, triangles, start, indices);
            indices *= 4;
            start -= indices;
        }

        // A seam can have multiple tangents, but must have one normal and one
        // snow support value or vertex displacement will open a crack.
        var weld = Weld(points);
        var normals = new Vector3[points.Count];
        var support = new Vector2[points.Count];
        for (int i = 0; i < finest; i += 3)
        {
            int a = weld[triangles[i]], b = weld[triangles[i+1]], c = weld[triangles[i+2]];
            Vector3 n = Vector3.Cross(points[b] - points[a], points[c] - points[a]);
            normals[a] += n;
            normals[b] += n;
            normals[c] += n;
        }
        for (int i = 0; i < points.Count; i++)
        {
            // Normalize once: both sides of the seam must displace bit-for-bit identically.
            Vector3 n = weld[i] == i ? normals[i].normalized : normals[weld[i]];
            normals[i] = n;
            support[i] = new Vector2(n.y, n.x);
        }

        mesh.Clear(false);
        mesh.SetVertices(points);
        mesh.SetUVs(0, uv);
        mesh.SetUVs(1, support);
        mesh.SetNormals(normals);
        mesh.SetTriangles(triangles, 0);
        mesh.lodCount = lods.Length;
        mesh.SetLods(lods, 0);
        mesh.RecalculateTangents();
        // At the default pixel threshold, step down at 512/256/128 px for
        // singles and 1024/512 px for clusters, which span multiple slabs.
        mesh.lodSelectionCurve = new Mesh.LodSelectionCurve { lodSlope = 1, lodBias = passes == 3 ? 10 : 11 };
    }

    static int[] Weld(List<Vector3> points)
    {
        var first = new Dictionary<Vector3, int>(points.Count);
        var weld = new int[points.Count];
        for (int i = 0; i < points.Count; i++)
        {
            if (!first.TryGetValue(points[i], out int index))
                first.Add(points[i], index = i);
            weld[i] = index;
        }
        return weld;
    }

    static (int, int) Edge(int a, int b) => a < b ? (a, b) : (b, a);

    static void Subdivide(List<Vector3> p, List<Vector2> uv, int[] triangles, int start, int count)
    {
        // Loop subdivision on the closed geometric surface, linear interpolation
        // on the UV charts. Never average UVs from opposite sides of a seam.
        var weld = Weld(p);
        var neighbours = new Vector3[p.Count];
        var degree = new int[p.Count];
        var opposite = new Dictionary<(int, int), Vector3>(count / 2);
        for (int i = start; i < start + count; i += 3)
        {
            int a = weld[triangles[i]], b = weld[triangles[i+1]], c = weld[triangles[i+2]];
            AddFace(a, b, c);
            AddFace(b, c, a);
            AddFace(c, a, b);
        }
        void AddFace(int a, int b, int c)
        {
            neighbours[a] += p[b];
            degree[a]++;
            var key = Edge(a, b);
            opposite.TryGetValue(key, out Vector3 other);
            opposite[key] = other + p[c];
        }

        var split = new Dictionary<(int, int), int>(count / 2);
        int Mid(int a, int b)
        {
            var key = Edge(a, b);
            if (split.TryGetValue(key, out int index)) return index;
            index = p.Count;
            split.Add(key, index);
            Vector3 sides = opposite[Edge(weld[a], weld[b])];
            p.Add((p[a] + p[b]) * 0.375f + sides * 0.125f);
            uv.Add((uv[a] + uv[b]) * 0.5f);
            return index;
        }
        int dst = start - 4 * count;
        void Emit(int a, int b, int c)
        {
            triangles[dst++] = a;
            triangles[dst++] = b;
            triangles[dst++] = c;
        }
        for (int i = start; i < start + count; i += 3)
        {
            int a = triangles[i], b = triangles[i+1], c = triangles[i+2];
            int ab = Mid(a, b), bc = Mid(b, c), ca = Mid(c, a);
            Emit(a, ab, ca);
            Emit(b, bc, ab);
            Emit(c, ca, bc);
            Emit(ab, bc, ca);
        }
        for (int i = 0; i < weld.Length; i++)
        {
            int j = weld[i], n = degree[j];
            float weight = n == 3 ? 3f / 16 : 3f / (8 * n);
            p[i] = (1 - n * weight) * p[i] + weight * neighbours[j];
        }
    }
}
