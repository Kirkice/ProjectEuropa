using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;

// One batch per terrain tile and species. Preserve the imported model's axis
// conversion and root pivot: these are not unit-height, Y-up mesh assets.
internal sealed class EuropaShelfGrowth
{
    sealed class Species
    {
        public readonly Mesh mesh;
        public readonly Material[] materials;
        public readonly Matrix4x4 modelToRoot;
        public readonly float height;

        public Species(string name)
        {
            var model = Resources.Load<GameObject>("Ocean/Growth/SM_" + name);
            var renderer = model.GetComponentInChildren<MeshRenderer>();
            mesh = renderer.GetComponent<MeshFilter>().sharedMesh;
            materials = renderer.sharedMaterials;
            modelToRoot = renderer.transform.localToWorldMatrix;
            height = renderer.bounds.size.y;
        }
    }

    readonly Species[] grass = { new("GrassPorous_01a"), new("SmallRuinsGrass_01a"), new("RuinsGrass_01a_Nanite") };
    readonly Species[] kelp = { new("CroissantKelp_01a"), new("BulbReed_01a"), new("CroissantKelp_01b"),
        new("BulbReed_01b"), new("AmberEyedKelp_Juvenile_02d"), new("BulbReed_01c") };
    readonly System.Random random = new(1983);
    readonly List<(Bounds bounds, Species plant, List<Matrix4x4> roots, float rangeSquared)> patches = new();

    static void Place(Species[] species, List<Matrix4x4>[] groups, int slot, Vector3 p, Quaternion rotation, float height, bool canopy)
    {
        var plant = species[slot];
        float scale = height / plant.height;
        // Do not stretch juvenile plants to fill a mature canopy slot.
        if (canopy) scale = Mathf.Min(scale, .72f + .04f * height);
        var transform = Matrix4x4.TRS(p, rotation, Vector3.one * scale) * plant.modelToRoot;
        (groups[slot] ??= new List<Matrix4x4>()).Add(transform);
    }

    internal void Plant(Vector3[] points, Vector3[] normals, Color32[] cover, float level)
    {
        var turf = new List<Matrix4x4>[grass.Length];
        var canopy = new List<Matrix4x4>[kelp.Length];
        int stride = EuropaShelf.Cells + 1;
        for (int j = 0; j < EuropaShelf.Cells; j++)
        for (int i = 0; i < EuropaShelf.Cells; i++)
        {
            int k = j * stride + i;
            if (cover[k].g < 130 || normals[k].y < .66f) continue;
            Vector3 p = points[k];
            if (p.y < level - 39 || Mathf.Abs(p.x) > 80 || p.z > 104) continue;
            float field = cover[k].g / 255f;
            if (p.x > 28 && p.x < 62 && p.y < level - 20 && p.z > -24 && p.z < 55 &&
                Mathf.Abs(p.x - 40f - 2f * Mathf.Sin(p.z * .13f)) > 3.5f &&
                random.NextDouble() < .067 * field && Mathf.PerlinNoise(p.x * .049f, 14 + p.z * .052f) > .43f)
            {
                float length = Mathf.Min(level - p.y - 5, 7 + (float)random.NextDouble() * 14);
                Place(kelp, canopy, random.Next(kelp.Length), p, Quaternion.Euler(0,360 * (float)random.NextDouble(),0), length, true);
            }
            if (random.NextDouble() > field * .94f) continue;
            // Jitter within the first triangle, never across the crest of a bank.
            float u = (float)random.NextDouble(), v = (float)random.NextDouble();
            if (u+v > 1) { u = 1-u; v = 1-v; }
            p += u * (points[k+1] - p) + v * (points[k+stride] - p);
            // Flow-aligned colonies taper into bare sand. Use world coordinates
            // so bands continue through tile boundaries without repeating.
            float band = Mathf.PerlinNoise(127 + p.x * .38f + p.z * .16f, 39 + p.z * .22f);
            if (band < .39f) continue;
            float coverHeight = Mathf.SmoothStep(.11f, .39f, (band - .39f) * 3.8f);
            float species = Mathf.PerlinNoise(26 + p.x * .19f, 88 + p.z * .24f);
            int slot = species < .41f ? 1 : species > .57f ? 0 : 2;
            float height = coverHeight * field * (.78f + .44f * (float)random.NextDouble());
            var rotation = Quaternion.FromToRotation(Vector3.up, normals[k]) * Quaternion.Euler(0, 360 * (float)random.NextDouble(), 0);
            Place(grass, turf, slot, p - .025f * normals[k], rotation, height, false);
        }
        for (int i = 0; i < turf.Length; i++)
            if (turf[i] != null) Add(turf[i], grass[i], 48);
        for (int i = 0; i < canopy.Length; i++)
            if (canopy[i] != null) Add(canopy[i], kelp[i], 110);
    }

    void Add(List<Matrix4x4> roots, Species plant, float range)
    {
        var bounds = new Bounds(roots[0].GetPosition(), Vector3.zero);
        var local = plant.mesh.bounds;
        // All planting transforms are uniform. Enclose the rotated mesh in a
        // sphere instead of assuming its pivot coincides with its centre.
        float radius = local.extents.magnitude;
        foreach (var root in roots)
        {
            var centre = root.MultiplyPoint3x4(local.center);
            var extent = Vector3.one * (radius * root.GetColumn(0).magnitude);
            bounds.Encapsulate(centre - extent);
            bounds.Encapsulate(centre + extent);
        }
        bounds.Expand(1.6f); // allowance for current displacement
        patches.Add((bounds, plant, roots, range * range));
    }

    internal void CastCanopy(System.Action<Mesh, Matrix4x4, int, Texture> cast)
    {
        foreach (var patch in patches)
        {
            if (System.Array.IndexOf(kelp, patch.plant) < 0) continue;
            var mesh = patch.plant.mesh;
            foreach (var root in patch.roots)
                for (int part = 0; part < mesh.subMeshCount; part++)
                    cast(mesh, root, part, null);
        }
    }

    internal void Draw(Camera cam, Plane[] planes)
    {
        Vector3 eye = cam.transform.position;
        foreach (var (bounds, plant, roots, rangeSquared) in patches)
        {
            if (bounds.SqrDistance(eye) > rangeSquared || !GeometryUtility.TestPlanesAABB(planes, bounds)) continue;
            for (int part = 0; part < plant.mesh.subMeshCount; ++part)
            {
                var rp = new RenderParams(plant.materials[part]) { camera = cam, worldBounds = bounds,
                    shadowCastingMode = ShadowCastingMode.Off, receiveShadows = false,
                    lightProbeUsage = LightProbeUsage.Off, reflectionProbeUsage = ReflectionProbeUsage.Off };
                for (int i = 0; i < roots.Count; i += 511)
                    Graphics.RenderMeshInstanced(rp, plant.mesh, part, roots, Mathf.Min(511, roots.Count - i), i);
            }
        }
    }
}
