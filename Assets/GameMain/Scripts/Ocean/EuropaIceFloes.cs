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
        public Vector3 anchor;
        public Quaternion rotation;
        public float scale, radius, phase;
        public readonly MaterialPropertyBlock properties = new();
    }

    const float FieldSize = 128f;
    const int Resolution = 1024;
    static readonly int Model = Shader.PropertyToID("_FloeModel");
    static readonly int Span = Shader.PropertyToID("_FloeSpan");
    readonly float level;
    readonly RenderTexture heights, mirror;
    readonly CommandBuffer capture;
    readonly int heightPass, mirrorPass;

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

        level = waterLevel;
        var sourceMaterial = Resources.Load<Material>(ResourceFolder + "EuropaIceFloe");
        if (!sourceMaterial) throw new InvalidOperationException("Missing EuropaIceFloe material.");
        material = new Material(sourceMaterial) { hideFlags = HideFlags.HideAndDontSave };
        heightPass = material.FindPass("IceThickness");
        mirrorPass = material.FindPass("IceMirror");

        foreach (var placement in file.placements)
        {
            if (string.IsNullOrEmpty(placement.mesh) || placement.position == null || placement.position.Length < 3)
                throw new InvalidDataException("Invalid ice floe placement.");
            var mesh = LoadMesh(placement.mesh);
            var position = new Vector3(placement.position[0], placement.position[1] + waterLevel, placement.position[2]);
            var rotation = Quaternion.Euler(placement.tiltX, placement.yaw, placement.tiltZ);
            float radius = mesh.bounds.extents.magnitude * placement.scale;
            var floe = new Instance { mesh = mesh, anchor = position, rotation = rotation,
                scale = placement.scale, radius = radius, phase = 2.4f * instances.Count };
            // Sample the water over a wider baseline for massive floes.
            floe.properties.SetVector(Span, new Vector4(Mathf.Clamp(radius * 0.39f, 1.2f, 5f),
                1f / (1f + radius * 0.057f), floe.phase, placement.scale));
            instances.Add(floe);
        }
        capture = new CommandBuffer { name = "Sea | ice footprint and reflection" };
        heights = Target("Ice span and waterline", Resolution, Resolution, true);
        mirror = Target("Ice reflection", 768, 432, false, 24);
        Shader.SetGlobalTexture("_FloeHeights", heights);
        Shader.SetGlobalTexture("_FloeMirror", mirror);
    }

    static RenderTexture Target(string name, int width, int height, bool mip, int depth = 0)
    {
        var rt = new RenderTexture(width, height, depth, RenderTextureFormat.ARGBHalf, RenderTextureReadWrite.Linear)
        {
            name = name, hideFlags = HideFlags.HideAndDontSave, wrapMode = TextureWrapMode.Clamp,
            filterMode = mip ? FilterMode.Trilinear : FilterMode.Bilinear,
            useMipMap = mip, autoGenerateMips = mip
        };
        rt.Create();
        return rt;
    }

    public void Draw(Camera cam, float time, RenderTexture waves, float patchLength)
    {
        Vector3 eye = cam.transform.position;
        bool reflect = eye.y > level - 1f;
        bool footprint = eye.y > level - 150f;
        // Snap the first two contact mips to world texels when the camera pans.
        const float step = 2f * FieldSize / Resolution;
        float cx = Mathf.Round(eye.x / step) * step;
        float cz = Mathf.Round(eye.z / step) * step;
        Shader.SetGlobalVector("_FloeField", new Vector4(cx, cz, footprint ? 1f / FieldSize : 0, time));
        material.SetTexture("_FloeWaves", waves);
        material.SetVector("_FloeEye", new Vector4(eye.x, eye.y, eye.z, 100f / Mathf.Max(1, patchLength)));
        capture.Clear();
        if (footprint)
        {
            capture.SetRenderTarget(heights);
            capture.ClearRenderTarget(false, true, Color.clear);
        }
        var parameters = new RenderParams(material)
        {
            camera = cam,
            shadowCastingMode = ShadowCastingMode.Off,
            receiveShadows = false,
            lightProbeUsage = LightProbeUsage.Off,
            reflectionProbeUsage = ReflectionProbeUsage.Off
        };
        foreach (var floe in instances)
        {
            float t = time * 0.058f + floe.phase;
            Vector3 position = floe.anchor + new Vector3(0.64f * Mathf.Sin(t), 0, 0.42f * Mathf.Cos(t * 1.31f));
            Quaternion turn = Quaternion.Euler(0, 2.6f * Mathf.Sin(t * 0.73f), 0);
            Matrix4x4 model = Matrix4x4.TRS(position, turn * floe.rotation, Vector3.one * floe.scale);
            floe.properties.SetMatrix(Model, model);
            parameters.matProps = floe.properties;
            parameters.worldBounds = new Bounds(position, Vector3.one * (2f * (floe.radius + 1.5f)));
            Graphics.RenderMesh(parameters, floe.mesh, 0, model);
            if (footprint && Mathf.Max(Mathf.Abs(position.x - cx), Mathf.Abs(position.z - cz)) < FieldSize * 0.5f + floe.radius + 1f)
                capture.DrawMesh(floe.mesh, model, material, 0, heightPass, floe.properties);
        }
        if (!footprint) return;

        if (reflect)
        {
            // Reflect only ice, not the ocean or the scene camera's post-processing.
            Matrix4x4 vp = GL.GetGPUProjectionMatrix(cam.nonJitteredProjectionMatrix, true) * cam.worldToCameraMatrix;
            Shader.SetGlobalMatrix("_FloeVP", vp);
            capture.SetRenderTarget(mirror);
            capture.ClearRenderTarget(true, true, Color.clear);
            foreach (var floe in instances)
                if ((floe.anchor - eye).sqrMagnitude < 260f * 260f)
                    capture.DrawMesh(floe.mesh, Matrix4x4.identity, material, 0, mirrorPass, floe.properties);
        }
        Graphics.ExecuteCommandBuffer(capture);
    }

    public void Dispose()
    {
        capture.Release();
        Shader.SetGlobalVector("_FloeField", Vector4.zero);
        Shader.SetGlobalTexture("_FloeHeights", null);
        Shader.SetGlobalTexture("_FloeMirror", null);
        Release(heights);
        Release(mirror);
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

    static void Release(RenderTexture texture)
    {
        texture.Release();
        if (Application.isPlaying) UnityEngine.Object.Destroy(texture);
        else UnityEngine.Object.DestroyImmediate(texture);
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
        // UV seams duplicate positions with different normals. Give each copy exactly
        // the same snow displacement to keep the cap watertight.
        var sums = new Dictionary<Vector3, Vector3>(vertexCount);
        for (int i = 0; i < vertexCount; i++)
        {
            sums.TryGetValue(vertices[i], out var sum);
            sums[vertices[i]] = sum + normals[i];
        }
        var support = new Vector2[vertexCount];
        for (int i = 0; i < vertexCount; i++)
        {
            var n = sums[vertices[i]].normalized;
            support[i] = new Vector2(n.y, n.x);
        }
        mesh.SetUVs(1, support);
        mesh.SetTriangles(indices, 0, false);
        mesh.RecalculateTangents();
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
