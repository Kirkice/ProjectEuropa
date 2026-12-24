using UnityEngine;

// A single static set of billboard seeds. Motion and visibility are evaluated on the GPU.
[RequireComponent(typeof(MeshFilter), typeof(MeshRenderer))]
public sealed class EuropaActivity : MonoBehaviour
{
    [SerializeField] MeshCollider surface;
    [SerializeField] Vector2[] fissure;
    // Baked surface points include distant vents beyond the playable collider.
    [SerializeField] Vector3[] vents;

    const int Crystals = 720, Dust = 180, PerVent = 192;
    Mesh seeds;

    void Awake()
    {
        int count = Crystals + Dust + PerVent * vents.Length;
        var positions = new Vector3[count * 4];
        var data = new Vector4[count * 4];
        var motion = new Vector4[count * 4];
        var indices = new int[count * 6];
        var random = new System.Random(601);
        float Range(float min, float max) => Mathf.Lerp(min, max, (float)random.NextDouble());
        int used = 0;
        var bounds = new Bounds();

        void Add(Vector3 origin, float kind, float phase, Vector3 velocity, float size)
        {
            if (used == 0) bounds = new Bounds(origin, Vector3.zero);
            else bounds.Encapsulate(origin);
            int v = used * 4, t = used * 6;
            for (int k = 0; k < 4; k++)
            {
                positions[v + k] = origin;
                data[v + k] = new Vector4((k & 1) * 2 - 1, (k & 2) - 1, kind, phase);
                motion[v + k] = new Vector4(velocity.x, velocity.y, velocity.z, size);
            }
            indices[t] = v; indices[t + 1] = v + 2; indices[t + 2] = v + 1;
            indices[t + 3] = v + 1; indices[t + 4] = v + 2; indices[t + 5] = v + 3;
            used++;
        }

        Bounds terrain = surface.bounds;
        bool Ground(Vector2 xz, out Vector3 point)
        {
            Vector3 origin = transform.TransformPoint(xz.x, 0, xz.y);
            origin.y = terrain.max.y + 1;
            bool found = surface.Raycast(new Ray(origin, Vector3.down), out var hit, terrain.size.y + 2);
            point = transform.InverseTransformPoint(hit.point);
            return found && Vector3.Dot(hit.normal, transform.up) > 0.55f;
        }

        for (int i = 0; i < Crystals; i++)
        {
            var xz = fissure[0] + new Vector2(Range(-24, 26), Range(-34, 10));
            if (Ground(xz, out var point) && point.y > 0)
                Add(point + Vector3.up * 0.014f, 0, Range(0, 1), Vector3.zero, Range(0.005f, 0.015f));
        }
        for (int i = 0; i < Dust; i++)
        {
            int segment = random.Next(fissure.Length - 1);
            Vector2 xz = Vector2.Lerp(fissure[segment], fissure[segment + 1], Range(0, 1));
            var origin = new Vector3(xz.x + Range(-0.85f, 0.85f), Range(0.35f, 1.2f), xz.y);
            var drift = new Vector3(Range(-0.09f, 0.09f), Range(0.22f, 0.52f), Range(-0.07f, 0.07f));
            Add(origin, 1, Range(0, 1), drift, i % 5 == 0 ? Range(0.38f, 1.1f) : Range(0.012f, 0.045f));
        }
        for (int j = 0; j < vents.Length; j++)
        {
            Vector3 source = vents[j];
            // Start mid-eruption and interleave short jets with taller plumes.
            float burst = 72f * j / vents.Length - 5f;
            float strength = Range(0.78f, 1f);
            for (int i = 0; i < PerVent; i++)
            {
                bool core = i % 3 == 0;
                float speed = Range(5.8f, 9.4f) * strength;
                float spread = core ? 0.28f : 1f;
                var jet = new Vector3(Range(-1.2f, 1.2f) * spread, speed, Range(-0.85f, 0.85f) * spread);
                float delay = burst + Range(0, core ? 8.5f : 5.8f);
                Add(source, 2, delay, jet, core ? Range(0.12f, 0.28f) : Range(0.65f, 1.65f));
            }
        }
        // Include the full ballistic arc and the expanding plume in frustum culling.
        bounds.Expand(new Vector3(48, 84, 48));
        seeds = new Mesh { name = "Europa ice activity" };
        seeds.SetVertices(positions, 0, used * 4);
        seeds.SetUVs(0, data, 0, used * 4);
        seeds.SetUVs(1, motion, 0, used * 4);
        seeds.SetTriangles(indices, 0, used * 6, 0, false);
        seeds.bounds = bounds;
        seeds.UploadMeshData(true);
        GetComponent<MeshFilter>().sharedMesh = seeds;
    }

    void OnDestroy() => Destroy(seeds);
}
