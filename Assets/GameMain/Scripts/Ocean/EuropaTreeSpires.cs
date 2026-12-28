using System;
using System.Collections.Generic;
using System.IO;
using UnityEngine;
using UnityEngine.Rendering;

/// <summary>Fixed reef habitats grown from the actual terrain triangles, not the camera position.</summary>
public sealed class EuropaTreeSpires : IDisposable
{
    const string Folder = "SubnauticaZero/TreeSpires/";
    [Serializable] sealed class Manifest { public Species[] prefabs; }
    [Serializable] sealed class Species { public string name; public Part[] meshes; }
    [Serializable] sealed class Part { public string file, material; }

    sealed class Batch
    {
        public Mesh mesh;
        public Material material;
        public readonly List<Matrix4x4> placements = new();
        public readonly List<Bounds> bounds = new();
        public readonly List<Matrix4x4> visible = new();
        public float range;
    }

    sealed class Colony
    {
        public Batch[] parts;
        public Bounds bounds;
        public Vector3 root, tip;
    }

    enum Habitat { Spire, Rock, Polyp, Lantern, Vent }
    readonly Dictionary<string, Colony> colonies = new();
    readonly List<Batch> batches = new();
    readonly List<Bounds> occupied = new();
    readonly GameObject solids = new("Reef collision") { hideFlags = HideFlags.HideAndDontSave };
    readonly List<Vector3> outlets = new();
    readonly EuropaReefLightGrid lights = new();
    readonly Plane[] planes = new Plane[6];
    readonly System.Random rng = new(15863);
    readonly EuropaSeaTerrain terrain;
    readonly EuropaVentPlumes plumes;
    public int EntityCount => occupied.Count;
    public int InstanceCount { get; private set; }

    public EuropaTreeSpires(EuropaSeaTerrain terrain)
    {
        this.terrain = terrain;
        var manifest = Resources.Load<TextAsset>(Folder + "TreeSpires_manifest");
        foreach (var species in JsonUtility.FromJson<Manifest>(manifest.text).prefabs)
            colonies.Add(species.name, Load(species));
        GrowReef();
        Physics.SyncTransforms();
        lights.Upload();
        plumes = new EuropaVentPlumes(outlets.ToArray());
    }

    Colony Load(Species species)
    {
        var colony = new Colony { parts = new Batch[species.meshes.Length] };
        var samples = new List<Vector3>();
        for (int i = 0; i < colony.parts.Length; i++)
        {
            var entry = species.meshes[i];
            var batch = new Batch
            {
                material = Resources.Load<Material>(Folder + entry.material),
                mesh = ReadMesh(entry.file, samples)
            };
            colony.parts[i] = batch;
            batches.Add(batch);
            if (i == 0) colony.bounds = batch.mesh.bounds;
            else colony.bounds.Encapsulate(batch.mesh.bounds);
        }
        // Roots and chimney outlets are often off-axis. Choose a real support vertex near
        // the base centroid and the centre of the vent rim instead of the prefab origin.
        float band = colony.bounds.size.y * 0.04f;
        int bottomCount = 0, topCount = 0;
        Vector3 baseCenter = default;
        foreach (Vector3 p in samples)
        {
            if (p.y <= colony.bounds.min.y + band) { baseCenter += p; bottomCount++; }
            if (p.y >= colony.bounds.max.y - band) { colony.tip += p; topCount++; }
        }
        baseCenter /= bottomCount;
        colony.tip /= topCount;
        float best = float.PositiveInfinity;
        foreach (Vector3 p in samples)
        {
            if (p.y > colony.bounds.min.y + band) continue;
            float score = (p - baseCenter).sqrMagnitude;
            if (score < best) { colony.root = p; best = score; }
        }
        return colony;
    }

    static Mesh ReadMesh(string name, List<Vector3> samples)
    {
        var asset = Resources.Load<TextAsset>(Folder + name);
        using var reader = new BinaryReader(new MemoryStream(asset.bytes, false));
        int count = reader.ReadInt32(), indexCount = reader.ReadInt32();
        if (count <= 0 || indexCount <= 0 || indexCount % 3 != 0 || reader.BaseStream.Length != 32L + count * 32L + indexCount * 4L)
            throw new InvalidDataException("Invalid reef mesh: " + name);
        Vector3 ReadVector() => new(reader.ReadSingle(), reader.ReadSingle(), reader.ReadSingle());
        var vertices = new Vector3[count];
        var normals = new Vector3[count];
        var uvs = new Vector2[count];
        var indices = new int[indexCount];
        for (int i = 0; i < count; i++) vertices[i] = ReadVector();
        for (int i = 0; i < count; i++) normals[i] = ReadVector();
        for (int i = 0; i < count; i++) uvs[i] = new Vector2(reader.ReadSingle(), reader.ReadSingle());
        for (int i = 0; i < indexCount; i++) indices[i] = reader.ReadInt32();
        samples.AddRange(vertices);
        var mesh = new Mesh { name = name, hideFlags = HideFlags.HideAndDontSave };
        if (count > 65535) mesh.indexFormat = IndexFormat.UInt32;
        mesh.SetVertices(vertices);
        mesh.SetNormals(normals);
        mesh.SetUVs(0, uvs);
        mesh.SetTriangles(indices, 0);
        mesh.RecalculateTangents();
        mesh.UploadMeshData(true);
        return mesh;
    }

    float Range(float a, float b) => Mathf.Lerp(a, b, (float)rng.NextDouble());
    Vector2 Offset(float min, float max)
    {
        float angle = Range(0, Mathf.PI * 2);
        return new Vector2(Mathf.Cos(angle), Mathf.Sin(angle)) * Mathf.Sqrt(Range(min * min, max * max));
    }

    void GrowReef()
    {
        // Fissures run diagonally across the lower benches. Reserve them before growing
        // the canopy; the cooler outer margin is colonised by smaller organisms.
        Vector2[] fissures = { new(13, -5), new(-24, 33), new(61, -67), new(-92, 85), new(116, 135) };
        foreach (var site in fissures)
        {
            for (int i = 0; i < 25; ++i)
            {
                Vector2 p = site + Offset(0, 4 + i * 0.42f);
                if (Place("thermal_vent", Habitat.Vent, p, Range(0.88f, 1.24f))) break;
            }
        }

        string[] pillars = { "tree_b", "spire_cluster_a", "spire_cluster_b", "spire_single_b", "spire_single_c", "spire_single_d", "spire_single_e" };
        var nurseries = new List<Vector2>();
        // A pair of flanking groves plus exposed outcrops on the plateau. Edge relief,
        // not arbitrary concentric radii, controls which sites carry large filter feeders.
        Vector2[] groves = { new(-24,-9), new(32,9), new(-36,54), new(48,-55), new(-65,-78), new(43,96) };
        for (int g = 0; g < 30; ++g)
        {
            Vector2 site = g < groves.Length ? groves[g] : new Vector2(Range(-245,245),Range(-235,245));
            for (int j = 0; j < 14; ++j)
            {
                Vector2 p = site + Offset(0, 6 + j);
                if (Mathf.Abs(p.x) < 16 && p.y > -45 && p.y < 60) continue;
                string species = g < groves.Length ? pillars[g % 3] : pillars[rng.Next(1, pillars.Length)];
                if (!Place(species, Habitat.Spire, p, Range(1.1f, 1.85f))) continue;
                nurseries.Add(p);
                for (int s = 0; s < 5; ++s)
                {
                    Vector2 outer = p + Offset(8, 21);
                    if (Place(pillars[rng.Next(3, pillars.Length)], Habitat.Spire, outer, Range(0.64f,1.14f)))
                        nurseries.Add(outer);
                }
                break;
            }
        }

        // Talus below steep walls. Rocks are deliberately smaller than the columns.
        for (int i = 0; i < 220; ++i)
        {
            Vector2 p = i < 100 ? Offset(10, 92) : Offset(72, 281);
            if (Place(i % 2 == 0 ? "eroded_rock_b" : "eroded_rock_c", Habitat.Rock, p, Range(0.12f,0.53f)))
                nurseries.Add(p);
        }
        foreach (var p in fissures) nurseries.Add(p);
        nurseries.AddRange(new Vector2[] { new(-12,-20), new(11,-19), new(-16,8), new(8,28), new(0,52) });
        string[] undergrowth = { "bio_funnel_crawler_a", "bio_funnel_crawler_b", "bio_tentacle_crawler", "coral_a" };
        foreach (var parent in nurseries)
        {
            int size = parent.sqrMagnitude < 8100 ? 16 : 5;
            for (int s = 0; s < size; ++s)
            {
                Vector2 p = parent + Offset(2, 12);
                if (!terrain.TrySurface(p.x, p.y, out Vector3 hit, out Vector3 normal)) continue;
                bool wall = normal.y < 0.77f;
                float nutrient = Mathf.PerlinNoise(7 + p.x * 0.059f, 21 + p.y * 0.059f);
                if (nutrient < 0.34f || terrain.WaterLevel - hit.y < 135f) continue;
                string species = wall ? (s % 2 == 0 ? "cliff_lantern_a" : "cliff_lantern_b") : undergrowth[rng.Next(4)];
                Place(species, wall ? Habitat.Lantern : Habitat.Polyp, p, Range(0.5f,1.45f) * (0.52f + nutrient), hit, normal);
            }
        }
    }

    bool Place(string name, Habitat kind, Vector2 p, float scale)
    {
        return terrain.TrySurface(p.x,p.y,out var hit,out var n) && Place(name,kind,p,scale,hit,n);
    }

    bool Place(string name, Habitat kind, Vector2 p, float scale, Vector3 hit, Vector3 n)
    {
        if (n.y < 0.22f || terrain.WaterLevel - hit.y < 75f) return false;
        if (kind == Habitat.Vent && (n.y < 0.76f || hit.y > terrain.WaterLevel - 355)) return false;
        if (kind == Habitat.Spire && (n.y < 0.73f || hit.y < terrain.WaterLevel - 450)) return false;
        if (kind == Habitat.Rock && (n.y < 0.43f || n.y > 0.998f)) return false;
        var c = colonies[name];
        float height = c.bounds.size.y * scale;
        float alignment = kind == Habitat.Spire || kind == Habitat.Vent ? 0.18f : 0.95f;
        var rotation = Quaternion.Slerp(Quaternion.identity, Quaternion.FromToRotation(Vector3.up,n), alignment)
                     * Quaternion.Euler(0,Range(0,360),0);
        float burial = kind == Habitat.Rock ? 0.29f : kind == Habitat.Spire ? 0.085f : 0.10f;
        Vector3 origin = hit - rotation * (c.root * scale) - n * (height * burial);
        var matrix = Matrix4x4.TRS(origin, rotation, Vector3.one * scale);
        Bounds bounds = TransformBounds(c.bounds, matrix);
        bounds.Expand(0.18f);
        // Reserve the whole dive line, not just the first point above the bed.
        var passage = new Vector3(0, bounds.center.y, Mathf.Clamp(bounds.center.z,-30,38));
        if (bounds.SqrDistance(passage) < 16f) return false;
        foreach (var other in occupied)
            if (bounds.Intersects(other)) return false;

        // Reject roots on a lip, or spanning a gap. Test along the tilted support plane,
        // rather than treating all four sides as if they were on horizontal ground.
        float radius = Mathf.Max(0.23f, Mathf.Min(c.bounds.extents.x,c.bounds.extents.z) * scale);
        float baseRadius = radius * (kind == Habitat.Rock ? 0.62f : 0.42f);
        for (int k = 0; k < 4; ++k)
        {
            Vector3 offset = rotation * (k < 2 ? Vector3.right : Vector3.forward) * ((k & 1) == 0 ? baseRadius : -baseRadius);
            if (!terrain.TrySurface(p.x + offset.x,p.y + offset.z,out var ground,out _)) return false;
            if (Mathf.Abs(ground.y - hit.y - offset.y) > 0.3f + height * burial) return false;
        }
        occupied.Add(bounds);
        if (kind == Habitat.Rock || kind == Habitat.Spire || kind == Habitat.Vent)
        {
            var solid = new GameObject(name) { layer = EuropaSeaTerrain.CollisionLayer, hideFlags = HideFlags.HideAndDontSave };
            solid.transform.SetParent(solids.transform, false);
            solid.transform.SetPositionAndRotation(origin, rotation);
            solid.transform.localScale = Vector3.one * scale;
            foreach (var part in c.parts)
                if (part.material.name != "TreeSpires_Bio")
                    solid.AddComponent<MeshCollider>().sharedMesh = part.mesh;
        }
        foreach (var part in c.parts)
        {
            part.placements.Add(matrix);
            part.bounds.Add(TransformBounds(part.mesh.bounds,matrix));
            part.range = kind == Habitat.Spire ? 235 : kind == Habitat.Polyp || kind == Habitat.Lantern ? 100 : 155;
            InstanceCount++;
        }
        Vector3 light = hit, color = Vector3.zero;
        float range = 0;
        if (kind == Habitat.Vent)
        {
            light = matrix.MultiplyPoint3x4(c.tip);
            outlets.Add(light);
            color = new Vector3(2.5f,0.49f,0.08f);
            range = 6;
        }
        else if (kind == Habitat.Lantern || name.StartsWith("bio_",StringComparison.Ordinal))
        {
            light = Vector3.Lerp(hit, matrix.MultiplyPoint3x4(c.tip), 0.62f);
            color = kind == Habitat.Lantern ? new Vector3(0.52f,0.96f,0.39f) : new Vector3(0.31f,0.13f,1.32f);
            range = Mathf.Clamp(height * 1.55f, 3, 8);
        }
        lights.Add(hit,n,radius * 1.32f,light,color,range);
        return true;
    }

    static Bounds TransformBounds(Bounds b, Matrix4x4 m)
    {
        Vector3 e = b.extents;
        float Extent(int i) => Mathf.Abs(m[i,0])*e.x + Mathf.Abs(m[i,1])*e.y + Mathf.Abs(m[i,2])*e.z;
        return new Bounds(m.MultiplyPoint3x4(b.center), 2f * new Vector3(Extent(0),Extent(1),Extent(2)));
    }

    internal float ClearAbove(Bounds lane)
    {
        float y = lane.center.y;
        foreach (var b in occupied)
        {
            if (b.max.x < lane.min.x || b.min.x > lane.max.x || b.max.z < lane.min.z || b.min.z > lane.max.z) continue;
            y = Mathf.Max(y, b.max.y + lane.extents.y + 0.5f);
        }
        return y;
    }

    public void Draw(Camera cam, float time)
    {
        GeometryUtility.CalculateFrustumPlanes(cam, planes);
        Vector3 eye = cam.transform.position;
        foreach (var batch in batches)
        {
            var visible = batch.visible;
            visible.Clear();
            for (int i = 0; i < batch.bounds.Count; i++)
            {
                Bounds b = batch.bounds[i];
                if (b.SqrDistance(eye) <= batch.range * batch.range && GeometryUtility.TestPlanesAABB(planes,b))
                    visible.Add(batch.placements[i]);
            }
            if (visible.Count == 0) continue;
            var rp = new RenderParams(batch.material) { camera = cam, shadowCastingMode = ShadowCastingMode.Off,
                receiveShadows = false, lightProbeUsage = LightProbeUsage.Off, reflectionProbeUsage = ReflectionProbeUsage.Off };
            for (int i = 0; i < visible.Count; i += 511)
                Graphics.RenderMeshInstanced(rp,batch.mesh,0,visible,Mathf.Min(511,visible.Count-i),i);
        }
        plumes.Draw(cam,time);
    }

    public void Dispose()
    {
        plumes.Dispose();
        lights.Dispose();
        solids.SetActive(false);
        if (Application.isPlaying) UnityEngine.Object.Destroy(solids);
        else UnityEngine.Object.DestroyImmediate(solids);
        foreach (var batch in batches)
        {
            if (Application.isPlaying) UnityEngine.Object.Destroy(batch.mesh);
            else UnityEngine.Object.DestroyImmediate(batch.mesh);
        }
    }
}
