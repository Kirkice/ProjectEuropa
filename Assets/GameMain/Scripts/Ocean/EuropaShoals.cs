using System;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;

/// <summary>World-anchored schools. Each visible circuit is a single instanced mesh submission.</summary>
internal sealed class EuropaShoals : IDisposable
{
    static readonly int Circuit = Shader.PropertyToID("_ShoalCircuit");
    static readonly int Style = Shader.PropertyToID("_ShoalStyle");
    const float Radius = 6f; // encloses the outer swimming lane, including tail and fins
    const float Range = 96f;

    struct School
    {
        public Bounds bounds;
        public Vector4 style;
        public float phase, speed;
        public int count;
    }

    readonly List<School> schools = new List<School>(242);
    readonly Plane[] frustum = new Plane[6];
    readonly MaterialPropertyBlock properties = new MaterialPropertyBlock();
    readonly Material material;
    readonly Mesh fish;

    public EuropaShoals(EuropaSeaTerrain terrain, EuropaTreeSpires reef)
    {
        material = Resources.Load<Material>("Ocean/Shoals");
        if (!material)
            throw new InvalidOperationException("Missing Resources/Ocean/Shoals material.");

        var random = new System.Random(18493);
        float Unit() => (float)random.NextDouble();

        void SchoolAt(float x, float z, float depth, float yaw, float phase, float warmth, int count)
        {
            // Survey the whole swept volume, not just the centre of the orbit. The topmost
            // surface includes the crowns of arches; leave room for growth on the rock.
            float floor = float.NegativeInfinity;
            for (float dz = -Radius; dz <= Radius; dz += 2f)
            for (float dx = -Radius; dx <= Radius; dx += 2f)
            {
                if (!terrain.TrySurface(x + dx, z + dz, out Vector3 p, out _))
                    return;
                floor = Mathf.Max(floor, p.y);
            }
            float y = Mathf.Max(terrain.WaterLevel - depth, floor + 7f);
            var lane = new Bounds(new Vector3(x, y, z), new Vector3(2f * Radius, 5f, 2f * Radius));
            y = reef.ClearAbove(lane);
            if (y > terrain.WaterLevel - 6f)
                return;
            lane.center = new Vector3(x, y, z);
            // Dense schools of small fry and more loosely spaced adult shoals.
            float maturity = Unit();
            schools.Add(new School
            {
                bounds = lane,
                style = new Vector4(Mathf.Cos(yaw), Mathf.Sin(yaw), warmth, maturity),
                phase = phase,
                speed = Mathf.Lerp(0.265f, 0.405f, Unit()),
                count = Mathf.RoundToInt(count * Mathf.Lerp(1.85f, 1.1f, maturity))
            });
        }

        // Cross-currents on either side of the descent, then over the two ledges.
        SchoolAt(-4.4f, -16.6f, 11.3f, 0.11f, 0f, 0.14f, 16);
        SchoolAt(7f, -10f, 7.6f, -0.2f, Mathf.PI, 0.97f, 22);
        SchoolAt(4.6f, -17f, 148.4f, -0.17f, 0f, 0.78f, 14);
        SchoolAt(-7.5f, -13f, 152.3f, 0.25f, Mathf.PI, 0.04f, 21);
        SchoolAt(-4.9f, -17.4f, 401.4f, -0.13f, 0f, 0.02f, 15);
        SchoolAt(7.8f, -12f, 397.4f, 0.15f, Mathf.PI, 0.91f, 17);
        SchoolAt(-22f, 4f, 420f, 0.9f, 1f, 0.9f, 23);
        SchoolAt(27f, 5f, 420f, -0.75f, 4f, 0.28f, 20);

        // Smaller migrating groups along the water column and around the outer reef.
        for (int i = 0; i < 10; ++i)
        {
            float angle = i * 2.4f;
            SchoolAt(19f * Mathf.Cos(angle), -30f + 19f * Mathf.Sin(angle),
                34f + i * 37f, angle, Unit() * 6.28f, Unit(), random.Next(9, 18));
        }
        for (int z = -560; z <= 560; z += 80)
        for (int x = -560; x <= 560; x += 80)
        {
            if (x == 0 && z == 0) continue;
            float depth = Unit() < 0.55f ? 470f : Mathf.Lerp(9f, 335f, Unit());
            SchoolAt(x + 48f * (Unit() - 0.5f), z + 48f * (Unit() - 0.5f), depth,
                Unit() * 6.28f, Unit() * 6.28f, Unit(), random.Next(10, 24));
        }
        fish = BuildFish();
    }

    public void Draw(Camera cam, float time)
    {
        if (!cam || !fish) return;
        GeometryUtility.CalculateFrustumPlanes(cam, frustum);
        Vector3 eye = cam.transform.position;
        var draw = new RenderParams(material)
        {
            camera = cam,
            matProps = properties,
            shadowCastingMode = ShadowCastingMode.Off,
            receiveShadows = false,
            lightProbeUsage = LightProbeUsage.Off,
            reflectionProbeUsage = ReflectionProbeUsage.Off
        };
        foreach (School school in schools)
        {
            if (school.bounds.SqrDistance(eye) > Range * Range ||
                !GeometryUtility.TestPlanesAABB(frustum, school.bounds)) continue;

            // All motion uses integral harmonics of this bounded phase, including the tail beat.
            float phase = (float)((time * (double)school.speed + school.phase) % (2.0 * Math.PI));
            Vector3 p = school.bounds.center;
            properties.SetVector(Circuit, new Vector4(p.x, p.y, p.z, phase));
            properties.SetVector(Style, school.style);
            draw.worldBounds = school.bounds;
            Graphics.RenderMeshPrimitives(draw, fish, 0, school.count);
        }
    }

    // +X is the snout. UV.z identifies the skin, fin membranes and raised lenses.
    static Mesh BuildFish()
    {
        var vertices = new List<Vector3>(176);
        var uv = new List<Vector3>(176);
        var indices = new List<int>(840);
        void Vertex(Vector3 p, float u, float v, float part)
        {
            vertices.Add(p);
            uv.Add(new Vector3(u, v, part));
        }
        void Triangle(int a, int b, int c)
        {
            indices.Add(a);
            indices.Add(b);
            indices.Add(c);
        }

        const int Sides = 10;
        void Section(float x, float centre, float height, float width)
        {
            int start = vertices.Count;
            for (int i = 0; i < Sides; ++i)
            {
                float a = i * (2f * Mathf.PI / Sides);
                float y = Mathf.Cos(a);
                Vertex(new Vector3(x, centre + height * y, width * Mathf.Sin(a)), x, y, 0f);
                int j = start + i, k = start + (i + 1) % Sides;
                if (start == 1) Triangle(0, j, k);
                else
                {
                    Triangle(j - Sides, j, k);
                    Triangle(j - Sides, k, k - Sides);
                }
            }
        }
        Vertex(new Vector3(0.408f, -0.02f, 0f), 0.408f, 0f, 0f);
        Section(0.397f, -0.016f, 0.029f, 0.032f);
        Section(0.352f, -0.006f, 0.072f, 0.058f);
        Section(0.293f, 0.003f, 0.106f, 0.079f);
        Section(0.212f, 0.008f, 0.132f, 0.092f);
        Section(0.112f, 0.015f, 0.146f, 0.098f);
        Section(-0.007f, 0.019f, 0.138f, 0.086f);
        Section(-0.128f, 0.022f, 0.101f, 0.059f);
        Section(-0.237f, 0.012f, 0.057f, 0.035f);
        Section(-0.318f, 0.002f, 0.027f, 0.018f);
        Section(-0.37f, 0f, 0.039f, 0.009f);
        int tip = vertices.Count;
        Vertex(new Vector3(-0.396f, 0f, 0f), -0.396f, 0f, 0f);
        for (int i = 0; i < Sides; ++i)
            Triangle(tip, tip - Sides + (i + 1) % Sides, tip - Sides + i);

        // Fans radiate out from an inset root. Separate upper and lower lobes cut a
        // deep crescent into the trailing edge of the tail.
        void Fan(Vector3 root, params Vector3[] edge)
        {
            int start = vertices.Count;
            Vertex(root, 0.5f, 0f, 1f);
            for (int i = 0; i < edge.Length; ++i)
            {
                Vertex(edge[i], (float)i / (edge.Length - 1), 1f, 1f);
                if (i > 0) Triangle(start, start + i, start + i + 1);
            }
        }
        Fan(new Vector3(-0.325f, 0f), new Vector3(-0.35f, 0.033f), new Vector3(-0.48f, 0.156f),
            new Vector3(-0.62f, 0.222f), new Vector3(-0.492f, 0.066f), new Vector3(-0.464f, 0.006f),
            new Vector3(-0.498f, -0.074f), new Vector3(-0.59f, -0.185f), new Vector3(-0.451f, -0.114f),
            new Vector3(-0.35f, -0.032f));
        Fan(new Vector3(0.038f, 0.1f), new Vector3(0.156f, 0.124f), new Vector3(0.011f, 0.232f),
            new Vector3(-0.134f, 0.267f), new Vector3(-0.079f, 0.178f), new Vector3(-0.232f, 0.063f));
        Fan(new Vector3(-0.088f, -0.049f), new Vector3(0.002f, -0.094f),
            new Vector3(-0.194f, -0.154f), new Vector3(-0.148f, -0.093f), new Vector3(-0.247f, -0.037f));
        for (int side = -1; side <= 1; side += 2)
        {
            Fan(new Vector3(0.161f, -0.022f, side * 0.081f), new Vector3(0.12f, 0.014f, side * 0.096f),
                new Vector3(-0.005f, -0.006f, side * 0.181f), new Vector3(-0.109f, -0.055f, side * 0.22f),
                new Vector3(0.023f, -0.1f, side * 0.147f), new Vector3(0.114f, -0.07f, side * 0.078f));
            int lens = vertices.Count;
            Vertex(new Vector3(0.29f, 0.03f, side * 0.097f), 0, 0, 2f);
            for (int i = 0; i < Sides; ++i)
            {
                float a = i * (2f * Mathf.PI / Sides);
                float u = Mathf.Cos(a), v = Mathf.Sin(a);
                float tilt = 0.012f * u + 0.009f * v;
                Vertex(new Vector3(0.29f + u * 0.042f, 0.03f + v * 0.042f,
                    side * (0.079f - tilt)), u, v, 2f);
                // Sink the dark rim beneath the cheek even on the curved side of the head.
                Vertex(new Vector3(0.29f + u * 0.048f, 0.03f + v * 0.048f,
                    side * (0.051f - tilt)), 1.15f * u, 1.15f * v, 2f);
                int j = lens + 1 + 2 * i, k = lens + 1 + 2 * ((i + 1) % Sides);
                Triangle(lens, j, k);
                Triangle(j, j + 1, k);
                Triangle(j + 1, k + 1, k);
            }
        }
        var mesh = new Mesh { name = "Europa • Crescentfin", hideFlags = HideFlags.HideAndDontSave };
        mesh.SetVertices(vertices);
        mesh.SetUVs(0, uv);
        mesh.SetTriangles(indices, 0);
        mesh.RecalculateNormals();
        mesh.UploadMeshData(true);
        return mesh;
    }

    public void Dispose()
    {
        if (Application.isPlaying) UnityEngine.Object.Destroy(fish);
        else UnityEngine.Object.DestroyImmediate(fish);
    }
}
