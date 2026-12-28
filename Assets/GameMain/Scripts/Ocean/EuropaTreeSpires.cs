using System;
using System.Collections.Generic;
using System.IO;
using UnityEngine;
using UnityEngine.Rendering;

/// <summary>
/// Subnautica: Below Zero Tree Spires biome scatter for the Sea dive site.
/// Exported LOD0 prefab geometry from Resources/SubnauticaZero/TreeSpires is placed
/// deterministically from the seabed height field. Shading is handled by Europa/Sea Flora
/// and the waterscape fog pass; every entity is drawn with Graphics.RenderMesh.
/// </summary>
public sealed class EuropaTreeSpires : IDisposable
{
    const string ResourceFolder = "SubnauticaZero/TreeSpires/";
    const ulong Seed = 0x7EE5B10EUL;
    const float ScatterRadius = 280f;
    const float KeepClearX = 0f;
    const float KeepClearZ = -22f;
    const float KeepClearRadius = 12f;
    const float SpawnX = 0f;
    const float SpawnZ = -30f;

    [Serializable]
    sealed class MeshData
    {
        public string file;
        public string material;
        public int vertices;
        public int triangles;
        public float[] boundsMin;
        public float[] boundsMax;
    }

    [Serializable]
    sealed class PrefabData
    {
        public string name;
        public string source;
        public MeshData[] meshes;
    }

    [Serializable]
    sealed class MaterialData
    {
        public string name;
        public string sourceMaterial;
        public string shader;
        public string mainTex;
        public string normalTex;
        public string emissionTex;
        public float[] color;
        public float[] emissionColor;
        public float normalStrength;
    }

    [Serializable]
    sealed class ManifestData
    {
        public PrefabData[] prefabs;
        public MaterialData[] materials;
    }

    sealed class MeshGroup
    {
        public Mesh mesh;
        public Material material;
        public float minY;
        public float height;
    }

    sealed class Prefab
    {
        public MeshGroup[] groups;
        public float minY;
        public float height;
    }

    struct Instance
    {
        public Mesh mesh;
        public Material material;
        public Matrix4x4 matrix;
        public Bounds bounds;
    }

    sealed class Rng
    {
        ulong state;

        public Rng(ulong seed)
        {
            state = seed;
        }

        public uint NextUInt()
        {
            state += 0x9E3779B97F4A7C15UL;
            ulong z = state;
            z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL;
            z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL;
            return (uint)((z ^ (z >> 31)) >> 32);
        }

        public float Value()
        {
            return (NextUInt() >> 8) * (1f / 16777216f);
        }

        public float Range(float min, float max)
        {
            return min + (max - min) * Value();
        }

        public int Range(int min, int maxExclusive)
        {
            return min + (int)(NextUInt() % (uint)(maxExclusive - min));
        }
    }

    readonly Func<float, float, float> heightAt;
    readonly Dictionary<string, Prefab> prefabs = new Dictionary<string, Prefab>();
    readonly Dictionary<string, Mesh> meshes = new Dictionary<string, Mesh>();
    readonly List<Mesh> ownedMeshes = new List<Mesh>();
    readonly List<Material> materials = new List<Material>();
    readonly List<Instance> instances = new List<Instance>();

    public int EntityCount { get; private set; }
    public int InstanceCount => instances.Count;

    public EuropaTreeSpires(Func<float, float, float> heightAt)
    {
        this.heightAt = heightAt ?? throw new ArgumentNullException(nameof(heightAt));

        var manifestAsset = Resources.Load<TextAsset>(ResourceFolder + "TreeSpires_manifest");
        if (manifestAsset == null)
            throw new InvalidOperationException("Missing TreeSpires_manifest.json.");
        var manifest = JsonUtility.FromJson<ManifestData>(manifestAsset.text);
        if (manifest == null || manifest.prefabs == null || manifest.prefabs.Length == 0 || manifest.materials == null)
            throw new InvalidDataException("TreeSpires_manifest.json is incomplete.");

        var materialMap = LoadMaterials(manifest.materials);
        foreach (var prefab in manifest.prefabs)
            LoadPrefab(prefab, materialMap);

        var rng = new Rng(Seed);
        var giantPositions = new List<Vector2>();
        PlaceGiants(rng, giantPositions);
        PlaceBioluminescence(rng, giantPositions);
        PlaceCentralLife(rng);
        PlaceRocks(rng, giantPositions);
        PlaceVents(rng, giantPositions);
    }

    public void Draw(Camera cam)
    {
        if (cam == null)
            return;
        for (int i = 0; i < instances.Count; i++)
        {
            var instance = instances[i];
            var parameters = new RenderParams(instance.material)
            {
                camera = cam,
                shadowCastingMode = ShadowCastingMode.Off,
                receiveShadows = false,
                lightProbeUsage = LightProbeUsage.Off,
                reflectionProbeUsage = ReflectionProbeUsage.Off,
                worldBounds = instance.bounds
            };
            Graphics.RenderMesh(parameters, instance.mesh, 0, instance.matrix);
        }
    }

    public void Dispose()
    {
        foreach (var mesh in ownedMeshes)
        {
            if (Application.isPlaying)
                UnityEngine.Object.Destroy(mesh);
            else
                UnityEngine.Object.DestroyImmediate(mesh);
        }
        ownedMeshes.Clear();
        meshes.Clear();
        prefabs.Clear();
        instances.Clear();
        foreach (var material in materials)
        {
            if (Application.isPlaying)
                UnityEngine.Object.Destroy(material);
            else
                UnityEngine.Object.DestroyImmediate(material);
        }
        materials.Clear();
    }

    Dictionary<string, Material> LoadMaterials(MaterialData[] entries)
    {
        var map = new Dictionary<string, Material>();
        foreach (var entry in entries)
        {
            var source = Resources.Load<Material>(ResourceFolder + entry.name);
            if (source == null)
                throw new InvalidOperationException("Missing Tree Spires material " + entry.name);
            var material = new Material(source) { hideFlags = HideFlags.HideAndDontSave };
            if (entry.color != null && entry.color.Length >= 3)
                material.SetColor("_Color", ToColor(entry.color, 1f));
            if (entry.emissionColor != null && entry.emissionColor.Length >= 3)
                material.SetColor("_EmissionColor", ToColor(entry.emissionColor, 1f));
            material.SetFloat("_NormalStrength", entry.normalStrength);
            material.SetTexture("_MainTex", LoadTexture(entry.mainTex));
            var normal = LoadTexture(entry.normalTex);
            if (normal != null)
                material.SetTexture("_NormalMap", normal);
            var emission = LoadTexture(entry.emissionTex);
            if (emission != null)
                material.SetTexture("_EmissionMap", emission);
            materials.Add(material);
            map[entry.name] = material;
        }
        return map;
    }

    static Color ToColor(float[] values, float alphaFallback)
    {
        return new Color(values[0], values[1], values[2], values.Length > 3 ? values[3] : alphaFallback);
    }

    static Texture2D LoadTexture(string name)
    {
        if (string.IsNullOrEmpty(name))
            return null;
        var texture = Resources.Load<Texture2D>(ResourceFolder + name);
        if (texture == null)
            throw new InvalidOperationException("Missing Tree Spires texture " + name);
        return texture;
    }

    void LoadPrefab(PrefabData data, Dictionary<string, Material> materialMap)
    {
        if (data.meshes == null || data.meshes.Length == 0)
            throw new InvalidDataException("Tree Spires prefab " + data.name + " has no meshes.");
        var groups = new MeshGroup[data.meshes.Length];
        float minY = float.PositiveInfinity;
        float maxY = float.NegativeInfinity;
        for (int i = 0; i < data.meshes.Length; i++)
        {
            var entry = data.meshes[i];
            if (!materialMap.TryGetValue(entry.material, out var material))
                throw new InvalidDataException("Unknown material " + entry.material + " on prefab " + data.name);
            var mesh = LoadMesh(entry.file);
            float lo = entry.boundsMin != null && entry.boundsMin.Length >= 3 ? entry.boundsMin[1] : mesh.bounds.min.y;
            float hi = entry.boundsMax != null && entry.boundsMax.Length >= 3 ? entry.boundsMax[1] : mesh.bounds.max.y;
            groups[i] = new MeshGroup { mesh = mesh, material = material, minY = lo, height = hi - lo };
            minY = Mathf.Min(minY, lo);
            maxY = Mathf.Max(maxY, hi);
        }
        prefabs[data.name] = new Prefab { groups = groups, minY = minY, height = maxY - minY };
    }

    Mesh LoadMesh(string name)
    {
        if (meshes.TryGetValue(name, out var existing))
            return existing;
        var asset = Resources.Load<TextAsset>(ResourceFolder + name);
        if (asset == null)
            throw new InvalidOperationException("Missing Tree Spires mesh " + name);
        var mesh = ReadMesh(asset, name);
        meshes[name] = mesh;
        ownedMeshes.Add(mesh);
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
        float[] boundsMin = ReadFloats(reader, 3);
        float[] boundsMax = ReadFloats(reader, 3);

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
        var indices = new int[indexCount];
        Buffer.BlockCopy(indexBytes, 0, indices, 0, indexCount * 4);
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
        mesh.bounds = new Bounds(
            new Vector3((boundsMin[0] + boundsMax[0]) * 0.5f, (boundsMin[1] + boundsMax[1]) * 0.5f, (boundsMin[2] + boundsMax[2]) * 0.5f),
            new Vector3(boundsMax[0] - boundsMin[0], boundsMax[1] - boundsMin[1], boundsMax[2] - boundsMin[2]));
        mesh.UploadMeshData(true);
        return mesh;
    }

    static float[] ReadFloats(BinaryReader reader, int count)
    {
        var bytes = reader.ReadBytes(count * 4);
        if (bytes.Length != count * 4)
            throw new EndOfStreamException("Truncated float data in Tree Spires mesh.");
        var values = new float[count];
        Buffer.BlockCopy(bytes, 0, values, 0, count * 4);
        return values;
    }

    static bool InKeepClear(float x, float z, float radius)
    {
        float dx = x - KeepClearX;
        float dz = z - KeepClearZ;
        return dx * dx + dz * dz < radius * radius;
    }

    static bool NearSpawn(float x, float z, float radius)
    {
        float dx = x - SpawnX;
        float dz = z - SpawnZ;
        return dx * dx + dz * dz < radius * radius;
    }

    static bool InViewCorridor(float x, float z, float margin)
    {
        return Mathf.Abs(x) < 30f + margin && z > -75f - margin && z < 145f + margin;
    }

    void SampleSurface(float x, float z, out float height, out float slope, out Vector3 normal)
    {
        const float e = 2.5f;
        float hl = heightAt(x - e, z);
        float hr = heightAt(x + e, z);
        float hd = heightAt(x, z - e);
        float hu = heightAt(x, z + e);
        height = heightAt(x, z);
        var n = new Vector3(hl - hr, 2f * e, hd - hu);
        float length = n.magnitude;
        normal = length > 1e-6f ? n / length : Vector3.up;
        slope = Mathf.Sqrt((hr - hl) * (hr - hl) + (hu - hd) * (hu - hd)) / (2f * e);
    }

    void Place(string prefabName, float x, float z, float scale, float yaw, float tilt, float sink)
    {
        if (!prefabs.TryGetValue(prefabName, out var prefab))
            throw new InvalidOperationException("Missing Tree Spires prefab " + prefabName);
        SampleSurface(x, z, out float ground, out _, out Vector3 normal);
        Quaternion rotation = Quaternion.Euler(0f, yaw, 0f);
        if (tilt > 0f)
        {
            Quaternion align = Quaternion.FromToRotation(Vector3.up, normal);
            rotation = Quaternion.Slerp(Quaternion.identity, align, tilt) * rotation;
        }
        float y = ground - prefab.minY * scale - prefab.height * scale * sink;
        Matrix4x4 matrix = Matrix4x4.TRS(new Vector3(x, y, z), rotation, new Vector3(scale, scale, scale));
        for (int i = 0; i < prefab.groups.Length; i++)
        {
            var group = prefab.groups[i];
            Vector3 center = matrix.MultiplyPoint3x4(group.mesh.bounds.center);
            Vector3 size = group.mesh.bounds.size * (scale * 1.2f);
            instances.Add(new Instance
            {
                mesh = group.mesh,
                material = group.material,
                matrix = matrix,
                bounds = new Bounds(center, size)
            });
        }
        EntityCount++;
    }

    void PlaceGiants(Rng rng, List<Vector2> giantPositions)
    {
        float[] inner = { 70f, 82f, 120f, 138f, 175f, 196f, 225f };
        float[] outer = { 112f, 120f, 168f, 178f, 238f, 256f, 272f };
        string[] centerpieces = { "spire_cluster_a", "tree_b", "spire_cluster_b", "tree_b", "spire_cluster_a", "spire_cluster_b", "tree_b" };
        int[] counts = { 3, 3, 3, 4, 3, 4, 3 };
        string[] fillers =
        {
            "spire_single_b", "spire_single_b", "spire_single_b", "spire_cluster_a", "spire_cluster_a",
            "spire_cluster_b", "spire_cluster_b", "spire_single_c", "spire_single_c",
            "spire_single_d", "spire_single_d", "spire_single_e"
        };

        var sites = new List<Vector2>();
        for (int s = 0; s < inner.Length; s++)
        {
            Vector2 best = Vector2.zero;
            float bestScore = float.NegativeInfinity;
            bool found = false;
            for (int attempt = 0; attempt < 320; attempt++)
            {
                float angle = rng.Range(0f, Mathf.PI * 2f);
                float radius = Mathf.Sqrt(rng.Range(inner[s] * inner[s], outer[s] * outer[s]));
                float x = Mathf.Cos(angle) * radius;
                float z = Mathf.Sin(angle) * radius;
                if (InKeepClear(x, z, 22f) || InViewCorridor(x, z, 24f))
                    continue;
                bool crowded = false;
                for (int k = 0; k < sites.Count; k++)
                {
                    float dx = sites[k].x - x;
                    float dz = sites[k].y - z;
                    if (dx * dx + dz * dz < 58f * 58f)
                    {
                        crowded = true;
                        break;
                    }
                }
                if (crowded)
                    continue;
                SampleSurface(x, z, out float h, out float slope, out _);
                float ring = (heightAt(x - 18f, z) + heightAt(x + 18f, z) + heightAt(x, z - 18f) + heightAt(x, z + 18f)) * 0.25f;
                float score = (h - ring) + 0.04f * (-h) - 1.5f * slope + rng.Range(0f, 5f);
                if (score > bestScore)
                {
                    bestScore = score;
                    best = new Vector2(x, z);
                    found = true;
                }
            }
            if (found)
                sites.Add(best);
        }

        for (int s = 0; s < sites.Count; s++)
        {
            Vector2 site = sites[s];
            for (int j = 0; j < counts[s]; j++)
            {
                string prefabName = j == 0 ? centerpieces[s] : fillers[rng.Range(0, fillers.Length)];
                float scale;
                switch (prefabName)
                {
                    case "tree_b": scale = rng.Range(3.0f, 4.2f); break;
                    case "spire_cluster_a": scale = rng.Range(2.6f, 3.8f); break;
                    case "spire_cluster_b": scale = rng.Range(2.4f, 3.6f); break;
                    case "spire_single_b": scale = rng.Range(3.0f, 5.0f); break;
                    case "spire_single_c": scale = rng.Range(3.5f, 6.0f); break;
                    case "spire_single_d": scale = rng.Range(3.5f, 6.0f); break;
                    default: scale = rng.Range(4.5f, 7.5f); break;
                }
                float yaw = rng.Range(0f, 360f);
                bool placed = false;
                for (int attempt = 0; attempt < 12 && !placed; attempt++)
                {
                    float angle = rng.Range(0f, Mathf.PI * 2f);
                    float dist = j == 0 ? rng.Range(0f, 4f) : rng.Range(9f, 22f);
                    float x = site.x + Mathf.Cos(angle) * dist;
                    float z = site.y + Mathf.Sin(angle) * dist;
                    if (InKeepClear(x, z, 18f) || InViewCorridor(x, z, 0f) || x * x + z * z > (ScatterRadius + 10f) * (ScatterRadius + 10f))
                        continue;
                    bool cramped = false;
                    for (int k = 0; k < giantPositions.Count; k++)
                    {
                        float dx = giantPositions[k].x - x;
                        float dz = giantPositions[k].y - z;
                        if (dx * dx + dz * dz < 11f * 11f)
                        {
                            cramped = true;
                            break;
                        }
                    }
                    if (cramped)
                        continue;
                    Place(prefabName, x, z, scale, yaw, 0f, 0.03f);
                    giantPositions.Add(new Vector2(x, z));
                    placed = true;
                }
            }
        }
    }

    void PlaceBioluminescence(Rng rng, List<Vector2> giantPositions)
    {
        string[] small = { "bio_funnel_crawler_a", "bio_funnel_crawler_b", "bio_tentacle_crawler", "coral_a" };
        int count = 0;
        for (int g = 0; g < giantPositions.Count && count < 92; g++)
        {
            int clusterSize = 2 + ((g % 2) == 0 ? 1 : 0);
            for (int k = 0; k < clusterSize; k++)
            {
                for (int attempt = 0; attempt < 12; attempt++)
                {
                    float angle = rng.Range(0f, Mathf.PI * 2f);
                    float dist = rng.Range(3.5f, 11.5f);
                    float x = giantPositions[g].x + Mathf.Cos(angle) * dist;
                    float z = giantPositions[g].y + Mathf.Sin(angle) * dist;
                    if (InKeepClear(x, z, 14f) || NearSpawn(x, z, 9f))
                        continue;
                    string prefabName = small[rng.Range(0, small.Length)];
                    float scale = prefabName == "coral_a" ? rng.Range(1.6f, 3.2f) : rng.Range(1.8f, 4.4f);
                    Place(prefabName, x, z, scale, rng.Range(0f, 360f), 0.55f, 0.12f);
                    count++;
                    break;
                }
            }
        }

        int lanterns = 0;
        var lanternPositions = new List<Vector2>();
        for (int attempt = 0; attempt < 2600 && lanterns < 32 && count < 98; attempt++)
        {
            float angle = rng.Range(0f, Mathf.PI * 2f);
            float radius = Mathf.Sqrt(rng.Range(18f * 18f, 275f * 275f));
            float x = Mathf.Cos(angle) * radius;
            float z = Mathf.Sin(angle) * radius;
            if (InKeepClear(x, z, 14f) || NearSpawn(x, z, 10f))
                continue;
            SampleSurface(x, z, out _, out float slope, out _);
            if (slope < 0.10f)
                continue;
            bool crowded = false;
            for (int k = 0; k < lanternPositions.Count; k++)
            {
                float dx = lanternPositions[k].x - x;
                float dz = lanternPositions[k].y - z;
                if (dx * dx + dz * dz < 7f * 7f)
                {
                    crowded = true;
                    break;
                }
            }
            if (crowded)
                continue;
            string prefabName = rng.Value() < 0.45f ? "cliff_lantern_a" : "cliff_lantern_b";
            Place(prefabName, x, z, rng.Range(2.2f, 4.4f), rng.Range(0f, 360f), 0.6f, 0.10f);
            lanternPositions.Add(new Vector2(x, z));
            lanterns++;
            count++;
        }

        // Smooth height fields may offer few steep slopes; anchor remaining lanterns to rock bases.
        for (int g = 0; g < giantPositions.Count && lanterns < 22 && count < 96; g++)
        {
            for (int attempt = 0; attempt < 8; attempt++)
            {
                float angle = rng.Range(0f, Mathf.PI * 2f);
                float dist = rng.Range(4.5f, 12f);
                float x = giantPositions[g].x + Mathf.Cos(angle) * dist;
                float z = giantPositions[g].y + Mathf.Sin(angle) * dist;
                if (InKeepClear(x, z, 14f) || NearSpawn(x, z, 9f))
                    continue;
                Place(rng.Value() < 0.5f ? "cliff_lantern_a" : "cliff_lantern_b", x, z, rng.Range(2.0f, 3.8f), rng.Range(0f, 360f), 0.5f, 0.10f);
                lanterns++;
                count++;
                break;
            }
        }
    }

    // Keep the approach to the descent open for large spires, but let glow plants,
    // corals and boulders colonize the foreground floor at the 400 m dive site.
    void PlaceCentralLife(Rng rng)
    {
        string[] plants = { "bio_funnel_crawler_a", "bio_funnel_crawler_b", "bio_tentacle_crawler", "coral_a" };
        string[] rocks = { "eroded_rock_b", "eroded_rock_c" };
        int planted = 0;
        int rocksPlaced = 0;
        for (int attempt = 0; attempt < 1400 && (planted < 120 || rocksPlaced < 18); attempt++)
        {
            float angle = rng.Range(0f, Mathf.PI * 2f);
            float radius = Mathf.Sqrt(rng.Range(16f * 16f, 125f * 125f));
            float x = Mathf.Cos(angle) * radius;
            float z = Mathf.Sin(angle) * radius;
            if (NearSpawn(x, z, 10f) || InKeepClear(x, z, 8f))
                continue;
            SampleSurface(x, z, out _, out float slope, out _);
            if (slope > 0.9f)
                continue;
            if (rocksPlaced < 18 && (planted >= 120 || rng.Value() < 0.22f))
            {
                Place(rocks[rng.Range(0, rocks.Length)], x, z, rng.Range(1.4f, 3.4f), rng.Range(0f, 360f), 0.6f, 0.20f);
                rocksPlaced++;
            }
            else if (planted < 120)
            {
                string name = plants[rng.Range(0, plants.Length)];
                float scale = name == "coral_a" ? rng.Range(1.8f, 3.6f) : rng.Range(2.0f, 4.8f);
                Place(name, x, z, scale, rng.Range(0f, 360f), 0.55f, 0.10f);
                planted++;
            }
        }
    }

    void PlaceRocks(Rng rng, List<Vector2> giantPositions)
    {
        string[] rocks = { "eroded_rock_b", "eroded_rock_c" };
        var positions = new List<Vector2>();
        for (int attempt = 0; attempt < 2200 && positions.Count < 20; attempt++)
        {
            float angle = rng.Range(0f, Mathf.PI * 2f);
            float radius = Mathf.Sqrt(rng.Range(44f * 44f, 276f * 276f));
            float x = Mathf.Cos(angle) * radius;
            float z = Mathf.Sin(angle) * radius;
            if (InKeepClear(x, z, 16f) || NearSpawn(x, z, 15f) || InViewCorridor(x, z, 0f))
                continue;
            bool crowded = false;
            for (int k = 0; k < positions.Count; k++)
            {
                float dx = positions[k].x - x;
                float dz = positions[k].y - z;
                if (dx * dx + dz * dz < 20f * 20f)
                {
                    crowded = true;
                    break;
                }
            }
            if (crowded)
                continue;
            for (int k = 0; k < giantPositions.Count; k++)
            {
                float dx = giantPositions[k].x - x;
                float dz = giantPositions[k].y - z;
                if (dx * dx + dz * dz < 14f * 14f)
                {
                    crowded = true;
                    break;
                }
            }
            if (crowded)
                continue;
            Place(rocks[rng.Range(0, rocks.Length)], x, z, rng.Range(0.9f, 2.1f), rng.Range(0f, 360f), 0.7f, 0.22f);
            positions.Add(new Vector2(x, z));
        }
    }

    void PlaceVents(Rng rng, List<Vector2> giantPositions)
    {
        var positions = new List<Vector2>();
        for (int attempt = 0; attempt < 800 && positions.Count < 3; attempt++)
        {
            float angle = rng.Range(0f, Mathf.PI * 2f);
            float radius = Mathf.Sqrt(rng.Range(85f * 85f, 235f * 235f));
            float x = Mathf.Cos(angle) * radius;
            float z = Mathf.Sin(angle) * radius;
            if (InKeepClear(x, z, 16f) || NearSpawn(x, z, 15f) || InViewCorridor(x, z, 0f))
                continue;
            bool crowded = false;
            for (int k = 0; k < positions.Count; k++)
            {
                float dx = positions[k].x - x;
                float dz = positions[k].y - z;
                if (dx * dx + dz * dz < 35f * 35f)
                {
                    crowded = true;
                    break;
                }
            }
            if (crowded)
                continue;
            for (int k = 0; k < giantPositions.Count; k++)
            {
                float dx = giantPositions[k].x - x;
                float dz = giantPositions[k].y - z;
                if (dx * dx + dz * dz < 16f * 16f)
                {
                    crowded = true;
                    break;
                }
            }
            if (crowded)
                continue;
            Place("thermal_vent", x, z, rng.Range(2.0f, 3.2f), rng.Range(0f, 360f), 0.25f, 0.10f);
            positions.Add(new Vector2(x, z));
        }
    }
}
