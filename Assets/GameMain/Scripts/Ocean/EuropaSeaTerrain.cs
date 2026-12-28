using System;
using System.IO;
using UnityEngine;
using UnityEngine.Rendering;

/// <summary>
/// Real Subnautica: Below Zero Tree Spires seabed height field around world (-88, -1400),
/// re-indexed to local Sea coordinates. Heights are sampled from the original CompiledOctreesCache.
/// </summary>
public sealed class EuropaSeaTerrain : IDisposable
{
    const string ResourcePath = "SubnauticaZero/Terrain/SeaTerrainHeight";
    readonly float[] axis;
    readonly float[] heights;
    readonly int resolution;
    readonly Mesh mesh;
    readonly Material material;
    readonly Matrix4x4 placement;
    readonly bool ownsMaterial;

    public Mesh Mesh => mesh;
    public int VertexCount => mesh ? mesh.vertexCount : 0;

    public EuropaSeaTerrain(float waterLevel)
    {
        var asset = Resources.Load<TextAsset>(ResourcePath);
        if (asset == null)
            throw new InvalidOperationException("Missing " + ResourcePath);
        using (var reader = new BinaryReader(new MemoryStream(asset.bytes)))
        {
            int nx = reader.ReadInt32();
            int nz = reader.ReadInt32();
            if (nx < 2 || nz != nx)
                throw new InvalidDataException("Invalid sea terrain dimensions.");
            resolution = nx;
            axis = new float[nx];
            for (int i = 0; i < nx; ++i)
                axis[i] = reader.ReadSingle();
            for (int i = 0; i < nx; ++i)
                reader.ReadSingle(); // same axis for Z
            heights = new float[nx * nx];
            for (int i = 0; i < heights.Length; ++i)
                heights[i] = reader.ReadSingle();
        }
        placement = Matrix4x4.Translate(new Vector3(0f, waterLevel, 0f));
        mesh = BuildMesh();
        var sourceMaterial = Resources.Load<Material>("SubnauticaZero/Terrain/SeaTerrain");
        if (sourceMaterial == null)
            throw new InvalidOperationException("Missing SeaTerrain material.");
        material = new Material(sourceMaterial) { hideFlags = HideFlags.HideAndDontSave };
        ownsMaterial = true;
        var mud = Resources.Load<Texture2D>("SubnauticaZero/Terrain/treespires_ground_mud_01_a_Albedo");
        var rock = Resources.Load<Texture2D>("SubnauticaZero/Terrain/treespires_ground_rock_01_a_Albedo");
        if (mud == null || rock == null)
            throw new InvalidOperationException("Missing Tree Spires seabed textures.");
        material.SetTexture("_MudAlbedo", mud);
        material.SetTexture("_RockAlbedo", rock);
        material.SetFloat("_WaterLevel", waterLevel);
    }

    Mesh BuildMesh()
    {
        int n = resolution;
        var vertices = new Vector3[n * n];
        var uvs = new Vector2[n * n];
        for (int z = 0; z < n; ++z)
        {
            for (int x = 0; x < n; ++x)
            {
                int index = z * n + x;
                float px = axis[x];
                float pz = axis[z];
                vertices[index] = new Vector3(px, heights[index], pz);
                uvs[index] = new Vector2(px / 16f, pz / 16f);
            }
        }
        var triangles = new int[(n - 1) * (n - 1) * 6];
        int cursor = 0;
        for (int z = 0; z < n - 1; ++z)
        {
            for (int x = 0; x < n - 1; ++x)
            {
                int a = z * n + x;
                int b = a + 1;
                int c = a + n;
                int d = c + 1;
                triangles[cursor++] = a;
                triangles[cursor++] = c;
                triangles[cursor++] = b;
                triangles[cursor++] = b;
                triangles[cursor++] = c;
                triangles[cursor++] = d;
            }
        }
        var result = new Mesh { name = "Subnautica Tree Spires Seabed", hideFlags = HideFlags.HideAndDontSave };
        result.indexFormat = IndexFormat.UInt32;
        result.vertices = vertices;
        result.uv = uvs;
        result.triangles = triangles;
        result.RecalculateNormals();
        result.RecalculateBounds();
        result.UploadMeshData(true);
        return result;
    }

    /// <summary>Bilinear seabed height in local Sea coordinates (water level = 0).</summary>
    public float SampleHeight(float x, float z)
    {
        int ix = UpperIndex(axis, x);
        int iz = UpperIndex(axis, z);
        int x0 = Mathf.Clamp(ix - 1, 0, resolution - 1);
        int x1 = Mathf.Clamp(ix, 0, resolution - 1);
        int z0 = Mathf.Clamp(iz - 1, 0, resolution - 1);
        int z1 = Mathf.Clamp(iz, 0, resolution - 1);
        float tx = x1 == x0 ? 0f : Mathf.InverseLerp(axis[x0], axis[x1], x);
        float tz = z1 == z0 ? 0f : Mathf.InverseLerp(axis[z0], axis[z1], z);
        float h00 = heights[z0 * resolution + x0];
        float h10 = heights[z0 * resolution + x1];
        float h01 = heights[z1 * resolution + x0];
        float h11 = heights[z1 * resolution + x1];
        return Mathf.Lerp(Mathf.Lerp(h00, h10, tx), Mathf.Lerp(h01, h11, tx), tz);
    }

    static int UpperIndex(float[] array, float value)
    {
        int low = 0, high = array.Length - 1;
        if (value <= array[0]) return 0;
        if (value >= array[high]) return high;
        while (low + 1 < high)
        {
            int mid = (low + high) >> 1;
            if (array[mid] <= value) low = mid;
            else high = mid;
        }
        return high;
    }

    public void Draw(Camera cam)
    {
        var parameters = new RenderParams(material)
        {
            camera = cam,
            shadowCastingMode = ShadowCastingMode.Off,
            receiveShadows = false,
            lightProbeUsage = LightProbeUsage.Off
        };
        Graphics.RenderMesh(parameters, mesh, 0, placement);
    }

    public void Dispose()
    {
        if (mesh)
        {
            if (Application.isPlaying) UnityEngine.Object.Destroy(mesh);
            else UnityEngine.Object.DestroyImmediate(mesh);
        }
        if (ownsMaterial && material)
        {
            if (Application.isPlaying) UnityEngine.Object.Destroy(material);
            else UnityEngine.Object.DestroyImmediate(material);
        }
    }
}
