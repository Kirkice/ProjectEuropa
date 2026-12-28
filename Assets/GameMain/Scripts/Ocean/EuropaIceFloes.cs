using System;
using System.Collections.Generic;
using System.IO;
using UnityEngine;
using UnityEngine.Rendering;

/// <summary>
/// Subnautica: Below Zero floating ice floes distributed around the Sea dive site.
/// Meshes are exported LOD0 prefab geometry; shading is handled by Europa/Ice Floe.
/// </summary>
public sealed class EuropaIceFloes : IDisposable
{
    const string ResourceFolder = "SubnauticaZero/IceFloes/";

    [Serializable]
    sealed class PlacementData
    {
        public string mesh;
        public float[] position;
        public float yaw;
        public float scale;
        public float tiltX;
        public float tiltZ;
    }

    [Serializable]
    sealed class PlacementFile
    {
        public PlacementData[] placements;
    }

    sealed class Instance
    {
        public Mesh mesh;
        public Matrix4x4 matrix;
    }

    readonly Dictionary<string, Mesh> meshes = new Dictionary<string, Mesh>();
    readonly List<Instance> instances = new List<Instance>();
    readonly Material material;

    public int Count => instances.Count;

    public EuropaIceFloes(float waterLevel)
    {
        var source = Resources.Load<TextAsset>(ResourceFolder + "IceFloes_placements");
        if (source == null)
            throw new InvalidOperationException("Missing IceFloes_placements.json");
        var file = JsonUtility.FromJson<PlacementFile>(source.text);
        if (file == null || file.placements == null || file.placements.Length == 0)
            throw new InvalidDataException("IceFloes_placements.json has no placements.");

        var sourceMaterial = Resources.Load<Material>(ResourceFolder + "EuropaIceFloe");
        if (sourceMaterial != null)
        {
            material = new Material(sourceMaterial) { hideFlags = HideFlags.HideAndDontSave };
        }
        else
        {
            var shader = Shader.Find("Europa/Ice Floe");
            if (shader == null)
                throw new InvalidOperationException("Missing Europa/Ice Floe shader.");
            material = new Material(shader) { hideFlags = HideFlags.HideAndDontSave };
        }
        material.SetTexture("_MainTex", LoadTexture("ice_floating_01_diffuse"));
        material.SetTexture("_BumpMap", LoadTexture("ice_floating_01_normal"));
        material.SetTexture("_SpecTex", LoadTexture("ice_floating_01_spec"));

        foreach (var placement in file.placements)
        {
            if (string.IsNullOrEmpty(placement.mesh) || placement.position == null || placement.position.Length < 3)
                throw new InvalidDataException("Invalid ice floe placement.");
            var mesh = LoadMesh(placement.mesh);
            var position = new Vector3(placement.position[0], placement.position[1] + waterLevel, placement.position[2]);
            var rotation = Quaternion.Euler(placement.tiltX, placement.yaw, placement.tiltZ);
            var scale = Vector3.one * Mathf.Max(0.01f, placement.scale);
            instances.Add(new Instance { mesh = mesh, matrix = Matrix4x4.TRS(position, rotation, scale) });
        }
    }

    public void Draw(Camera cam)
    {
        var parameters = new RenderParams(material)
        {
            camera = cam,
            shadowCastingMode = ShadowCastingMode.Off,
            receiveShadows = false,
            lightProbeUsage = LightProbeUsage.Off,
            reflectionProbeUsage = ReflectionProbeUsage.Off
        };
        for (int i = 0; i < instances.Count; i++)
        {
            var instance = instances[i];
            Graphics.RenderMesh(parameters, instance.mesh, 0, instance.matrix);
        }
    }

    public void Dispose()
    {
        foreach (var mesh in meshes.Values)
        {
            if (Application.isPlaying)
                UnityEngine.Object.Destroy(mesh);
            else
                UnityEngine.Object.DestroyImmediate(mesh);
        }
        meshes.Clear();
        instances.Clear();
        if (material)
        {
            if (Application.isPlaying)
                UnityEngine.Object.Destroy(material);
            else
                UnityEngine.Object.DestroyImmediate(material);
        }
    }

    static Texture2D LoadTexture(string name)
    {
        var texture = Resources.Load<Texture2D>(ResourceFolder + name);
        if (texture == null)
            throw new InvalidOperationException("Missing ice floe texture " + name);
        return texture;
    }

    Mesh LoadMesh(string name)
    {
        if (meshes.TryGetValue(name, out var existing))
            return existing;
        var asset = Resources.Load<TextAsset>(ResourceFolder + name);
        if (asset == null)
            throw new InvalidOperationException("Missing ice floe mesh " + name);
        var mesh = ReadMesh(asset, name);
        meshes[name] = mesh;
        return mesh;
    }

    static Mesh ReadMesh(TextAsset asset, string name)
    {
        using var stream = new MemoryStream(asset.bytes, false);
        using var reader = new BinaryReader(stream);
        int vertexCount = reader.ReadInt32();
        int indexCount = reader.ReadInt32();
        if (vertexCount <= 0 || indexCount <= 0 || indexCount % 3 != 0)
            throw new InvalidDataException("Invalid mesh header in " + name);

        float[] position = ReadFloats(reader, vertexCount * 3);
        float[] normal = ReadFloats(reader, vertexCount * 3);
        float[] uv = ReadFloats(reader, vertexCount * 2);
        var indexBytes = reader.ReadBytes(indexCount * 4);
        if (indexBytes.Length != indexCount * 4)
            throw new InvalidDataException("Truncated mesh data in " + name);
        var indices = new int[indexCount];
        Buffer.BlockCopy(indexBytes, 0, indices, 0, indexCount * 4);
        reader.ReadBytes(24); // boundsMin[3], boundsMax[3]; recomputed below.

        var vertices = new Vector3[vertexCount];
        var normals = new Vector3[vertexCount];
        var uvs = new Vector2[vertexCount];
        for (int i = 0; i < vertexCount; i++)
        {
            int p = i * 3;
            vertices[i] = new Vector3(position[p], position[p + 1], position[p + 2]);
            normals[i] = new Vector3(normal[p], normal[p + 1], normal[p + 2]);
            uvs[i] = new Vector2(uv[i * 2], uv[i * 2 + 1]);
        }
        for (int i = 0; i < indexCount; i++)
        {
            if (indices[i] < 0 || indices[i] >= vertexCount)
                throw new InvalidDataException("Out-of-range index in " + name);
        }

        var mesh = new Mesh { name = name, hideFlags = HideFlags.HideAndDontSave };
        if (vertexCount > 65535)
            mesh.indexFormat = IndexFormat.UInt32;
        mesh.SetVertices(vertices);
        mesh.SetNormals(normals);
        mesh.SetUVs(0, uvs);
        mesh.SetTriangles(indices, 0, false);
        mesh.RecalculateBounds();
        mesh.UploadMeshData(true);
        return mesh;
    }

    static float[] ReadFloats(BinaryReader reader, int count)
    {
        var bytes = reader.ReadBytes(count * 4);
        if (bytes.Length != count * 4)
            throw new EndOfStreamException("Truncated ice floe mesh.");
        var values = new float[count];
        Buffer.BlockCopy(bytes, 0, values, 0, bytes.Length);
        return values;
    }
}
