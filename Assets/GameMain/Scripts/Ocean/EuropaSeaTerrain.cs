using System;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;

/// <summary>Fixed world-space seafloor, including the rock above the navigable passages.</summary>
public sealed class EuropaSeaTerrain : IDisposable
{
    internal const int CollisionLayer = 2;
    const int Cells = 36;
    const float DetailRange = 140f;
    const float DrawRange = 310f;

    // Widen the sampling interval gradually outside the central caldera. All tiles,
    // including the overscan beyond the dive area, still share one sample lattice.
    static readonly int[] Radii = { 0, 32, 76, 132, 204, 292, 396, 516, 652, 804 };
    readonly float[] axis;
    readonly float[] bed;
    readonly Material material;
    readonly GameObject collisionRoot;
    readonly List<Chunk> chunks = new List<Chunk>();
    readonly int deepCount, rockCount;
    readonly EuropaShelfGrowth growth;
    readonly List<GameObject> sceneRoots = new();
    readonly List<MeshRenderer> casters = new();
    RenderTexture sunlight;
    Vector3 lastSun;
    float lastRefraction;
    readonly Plane[] planes = new Plane[6];

    public float WaterLevel { get; }

    readonly struct Chunk
    {
        public readonly Mesh full, distant;
        public readonly MeshCollider collider;
        public readonly Bounds bounds;

        public Chunk(GameObject owner, Mesh full, Mesh distant)
        {
            this.full = full;
            this.distant = distant;
            bounds = full.bounds;
            collider = owner.AddComponent<MeshCollider>();
            collider.sharedMesh = full;
            full.UploadMeshData(true);
            distant.UploadMeshData(true);
        }
    }

    public EuropaSeaTerrain(float waterLevel)
    {
        WaterLevel = waterLevel;
        material = Resources.Load<Material>("SubnauticaZero/Terrain/SeaTerrain");
        if (!material)
            throw new InvalidOperationException("Missing SeaTerrain material.");

        int half = (Radii.Length - 1) * Cells;
        axis = new float[2 * half + 1];
        for (int i = 0; i < half; i++)
        {
            int tile = i / Cells;
            float distance = Mathf.Lerp(Radii[tile], Radii[tile + 1], (i % Cells) / (float)Cells);
            axis[half + i] = distance;
            axis[half - i] = -distance;
        }
        axis[0] = -Radii[Radii.Length - 1];
        axis[2 * half] = -axis[0];
        bed = new float[axis.Length * axis.Length];
        for (int j = 0; j < axis.Length; j++)
            for (int i = 0; i < axis.Length; i++)
                bed[j * axis.Length + i] = WaterLevel + EuropaSeabedRelief.Height(axis[i], axis[j]);

        // Identity, no Rigidbody and no parent: wave-grid recentering never moves physics.
        collisionRoot = new GameObject("Europa | Seafloor collision")
        {
            hideFlags = HideFlags.HideAndDontSave,
            layer = CollisionLayer
        };
        try
        {
            var cover = new byte[bed.Length];
            BuildGalleries(cover);
            growth = new EuropaShelfGrowth();
            deepCount = chunks.Count;
            BuildShelf();
            rockCount = chunks.Count;
            var grid = new Grid(Cells, Cells, false);
            for (int z = 0; z < axis.Length - 1; z += Cells)
            {
                for (int x = 0; x < axis.Length - 1; x += Cells)
                {
                    FillTile(grid, x, z, cover);
                    chunks.Add(grid.Bake(collisionRoot, "Caldera shelf"));
                }
            }
        }
        catch
        {
            Dispose();
            throw;
        }
    }

    void BuildGalleries(byte[] cover)
    {
        // Short spans and long galleries each share one topology per density.
        var grids = new Dictionary<(int, int), Grid>();
        foreach (var passage in EuropaSeabedRelief.Passages)
        {
            var size = (passage.Across, passage.Around);
            if (!grids.TryGetValue(size, out Grid rock))
            {
                rock = new Grid(passage.Across, passage.Around, true);
                grids.Add(size, rock);
            }
            passage.Sculpt(rock.position, rock.visibility, WaterLevel);
            rock.CalculateWrappedNormals();
            Chunk chunk = rock.Bake(collisionRoot, "Basalt gallery");
            chunks.Add(chunk);
            BakeCover(chunk, cover);
        }
    }

    void BuildShelf()
    {
        var bridge = EuropaSeabedRelief.ShelfBridge;
        var arch = new Grid(bridge.Across, bridge.Around, true);
        bridge.Sculpt(arch.position, arch.visibility, WaterLevel);
        arch.CalculateWrappedNormals();
        var span = arch.Bake(collisionRoot, "Tidal bridge");
        chunks.Add(span);
        const int cells = EuropaShelf.Cells, stride = EuropaShelf.Width + 1;
        var points = new Vector3[stride * (EuropaShelf.Length + 1)];
        for (int row = 0; row <= EuropaShelf.Length; row++)
        for (int col = 0; col <= EuropaShelf.Width; col++)
            points[row * stride + col] = EuropaShelf.Point(col, row) + Vector3.up * WaterLevel;

        var grid = new Grid(cells, cells, false);
        for (int row = 0; row < EuropaShelf.Length; row += cells)
        for (int col = 0; col < EuropaShelf.Width; col += cells)
        {
            int v = 0;
            for (int j = row; j <= row + cells; j++)
            for (int i = col; i <= col + cells; i++, v++)
            {
                int k = j * stride + i;
                Vector3 p = points[k];
                Vector3 left = points[i == 0 ? k : k - 1], right = points[i == EuropaShelf.Width ? k : k + 1];
                Vector3 back = points[j == 0 ? k : k - stride], front = points[j == EuropaShelf.Length ? k : k + stride];
                Vector3 n = Vector3.Cross(front - back, right - left).normalized;
                grid.position[v] = p;
                grid.normal[v] = n;
                float crease = Vector3.Dot(left + right + back + front - 4 * p, n);
                float sky = Mathf.Clamp01(.82f + .17f * n.y - .42f * Mathf.Clamp01(crease));
                if (p.y > WaterLevel - 64 && i >= 10 && i <= EuropaShelf.Width-10 && j <= EuropaShelf.Length-10)
                {
                    // Short and long horizons give recessed gullies a soft shadow.
                    float Horizon(int step)
                    {
                        Vector3 d = points[k + step] - p;
                        return Mathf.Max(0, Vector3.Dot(n, d.normalized));
                    }
                    float horizon = Mathf.Max(Horizon(3), Horizon(10)) + Mathf.Max(Horizon(-3), Horizon(-10))
                        + Mathf.Max(Horizon(3*stride), Horizon(10*stride)) + Mathf.Max(Horizon(-3*stride), Horizon(-10*stride));
                    sky *= Mathf.Max(.26f, 1 - .49f * horizon);
                }
                if (span.bounds.SqrDistance(p) < 400 && p.y < span.bounds.max.y &&
                    span.collider.Raycast(new Ray(p, Vector3.up), out var roof, 22))
                    sky *= Mathf.Lerp(.24f, .78f, roof.distance / 22);
                float turf = p.y > WaterLevel - 55 && n.y > .25f ? EuropaShelf.Turf(p.x, p.z) : 0;
                grid.visibility[v] = new Color32((byte)(255 * sky), (byte)(255 * turf), 0, 255);
            }
            chunks.Add(grid.Bake(collisionRoot, "Glacial shelf"));
            if (row >= cells) growth.Plant(grid.position, grid.normal, grid.visibility, WaterLevel);
        }
    }

    int Interval(float coordinate)
    {
        int lo = 0, hi = axis.Length - 1;
        while (hi - lo > 1)
        {
            int middle = (lo + hi) / 2;
            if (coordinate < axis[middle]) hi = middle;
            else lo = middle;
        }
        return lo;
    }

    // Project the actual vaults onto the floor once; filter the silhouette when
    // shading so a cavern mouth has a penumbra rather than a black outline.
    void BakeCover(Chunk rock, byte[] cover)
    {
        Vector3 min = rock.bounds.min, max = rock.bounds.max;
        int x0 = Interval(min.x), x1 = Interval(max.x), z1 = Interval(max.z);
        for (int j = Interval(min.z); j <= z1; j++)
        {
            for (int i = x0; i <= x1; i++)
            {
                int index = j * axis.Length + i;
                var ray = new Ray(new Vector3(axis[i], WaterLevel, axis[j]), Vector3.down);
                if (rock.collider.Raycast(ray, out _, WaterLevel - bed[index]))
                    cover[index] = 1;
            }
        }
    }

    void FillTile(Grid grid, int x, int z, byte[] cover)
    {
        int n = axis.Length;
        int v = 0;
        for (int j = z; j <= z + Cells; j++)
        {
            int near = Mathf.Max(j - 1, 0), far = Mathf.Min(j + 1, n - 1);
            for (int i = x; i <= x + Cells; i++, v++)
            {
                int left = Mathf.Max(i - 1, 0), right = Mathf.Min(i + 1, n - 1);
                int p = j * n + i;
                float h = bed[p];
                grid.position[v] = new Vector3(axis[i], h, axis[j]);
                float dx = (bed[j * n + left] - bed[j * n + right]) / (axis[right] - axis[left]);
                float dz = (bed[near * n + i] - bed[far * n + i]) / (axis[far] - axis[near]);
                grid.normal[v] = new Vector3(dx, 1f, dz).normalized;

                float occlusion = 0f;
                if (i >= 3 && j >= 3 && i < n - 3 && j < n - 3)
                {
                    // Positive curvature of the two local horizons darkens gullies
                    // and talus contacts without baking a light direction into the cliff.
                    float cx = (bed[p - 3] + bed[p + 3] - 2f * h) / (axis[i + 3] - axis[i - 3]);
                    float cz = (bed[p - 3*n] + bed[p + 3*n] - 2f * h) / (axis[j + 3] - axis[j - 3]);
                    float roof = 4 * cover[p] + cover[p - 3] + cover[p + 3] + cover[p - 3*n] + cover[p + 3*n];
                    occlusion = 0.1f * roof + 0.27f * (Mathf.Clamp01(cx) + Mathf.Clamp01(cz));
                }
                grid.visibility[v] = new Color32((byte)(255f * Mathf.Max(0.14f, 1f - occlusion)), 255, 255, 255);
            }
        }
    }

    /// <summary>Highest upward-facing surface and geometric normal, in absolute world space.</summary>
    public bool TrySurface(float x, float z, out Vector3 position, out Vector3 normal)
        => Sample(x, z, rockCount, out position, out normal);

    // Deep colonies live below the overhang, not on the sunlit shelf above them.
    internal bool TryDeepBed(float x, float z, out Vector3 position, out Vector3 normal)
        => Sample(x, z, deepCount, out position, out normal);

    bool Sample(float x, float z, int count, out Vector3 position, out Vector3 normal)
    {
        int n = axis.Length;
        if (x < axis[0] || x > axis[n - 1] || z < axis[0] || z > axis[n - 1])
        {
            position = default;
            normal = default;
            return false;
        }

        int i = Interval(x), j = Interval(z);
        int a = j * n + i;
        float width = axis[i + 1] - axis[i], depth = axis[j + 1] - axis[j];
        float u = (x - axis[i]) / width, v = (z - axis[j]) / depth;
        // Both full-resolution tile triangles share the diagonal u + v = 1.
        bool second = u + v > 1f;
        float h = bed[second ? a + n + 1 : a];
        float dhx = second ? h - bed[a + n] : bed[a + 1] - h;
        float dhz = second ? h - bed[a + 1] : bed[a + n] - h;
        h += dhx * (second ? u - 1f : u) + dhz * (second ? v - 1f : v);
        position = new Vector3(x, h, z);
        normal = new Vector3(-dhx / width, 1f, -dhz / depth).normalized;

        // Direct shape queries work immediately, including before the first Draw
        // or physics step. Other Ignore Raycast objects can never enter this result.
        var ray = new Ray(new Vector3(x, WaterLevel, z), Vector3.down);
        for (int k = 0; k < count; k++)
        {
            Chunk rock = chunks[k];
            Vector3 min = rock.bounds.min, max = rock.bounds.max;
            if (x < min.x || x > max.x || z < min.z || z > max.z || max.y <= position.y)
                continue;
            if (rock.collider.Raycast(ray, out RaycastHit hit, WaterLevel - position.y))
            {
                position = hit.point;
                normal = hit.normal;
            }
        }
        return true;
    }

    // Cache the highest opaque surface along the refracted sun ray. The
    // shelf is fixed in world space; moving a camera never invalidates it.
    internal void UpdateSunlight(UnityEngine.SceneManagement.Scene scene)
    {
        Vector3 sun = Shader.GetGlobalVector("_OceanFogSunParams");
        float refraction = Shader.GetGlobalVector("_OceanOptics").y;
        if (Application.isPlaying && sunlight && sunlight.IsCreated() &&
            lastSun == sun && lastRefraction == refraction) return;

        if (!sunlight)
        {
            sunlight = new RenderTexture(2048, 2048, 0, RenderTextureFormat.RHalf, RenderTextureReadWrite.Linear)
            {
                name = "Shelf | refracted sunlight", hideFlags = HideFlags.HideAndDontSave,
                wrapMode = TextureWrapMode.Clamp, filterMode = FilterMode.Point
            };
        }
        if (!sunlight.IsCreated()) sunlight.Create();
        lastSun = sun;
        lastRefraction = refraction;
        CaptureSunlight(scene);
    }

    void CaptureSunlight(UnityEngine.SceneManagement.Scene scene)
    {
        var cmd = CommandBufferPool.Get("Shelf | sun occlusion");
        try
        {
            cmd.SetRenderTarget(sunlight);
            cmd.ClearRenderTarget(false, true, Color.clear);
            int pass = material.FindPass("ShelfSun");
            int transformId = Shader.PropertyToID("_ShelfCaster");
            int maskId = Shader.PropertyToID("_ShelfOpacity");
            void Cast(Mesh mesh, Matrix4x4 matrix, int part, Texture mask)
            {
                cmd.SetGlobalMatrix(transformId, matrix);
                cmd.SetGlobalTexture(maskId, mask ? mask : Texture2D.whiteTexture);
                cmd.DrawMesh(mesh, Matrix4x4.identity, material, part, pass);
            }

            for (int i = deepCount; i < rockCount; i++)
                Cast(chunks[i].full, Matrix4x4.identity, 0, null);

            scene.GetRootGameObjects(sceneRoots);
            foreach (var root in sceneRoots)
            {
                if (!root.activeInHierarchy) continue;
                root.GetComponentsInChildren(false, casters);
                foreach (var r in casters)
                {
                    var mat = r.sharedMaterial;
                    if (!r.enabled || !mat || !(mat.HasProperty("_LeafCards") ||
                        (mat.HasProperty("_Habitat") && mat.GetFloat("_Habitat") == 5))) continue;
                    if (!r.TryGetComponent<MeshFilter>(out var filter) || !filter.sharedMesh) continue;
                    var mask = mat.IsKeywordEnabled("_LEAF_CARDS") ? mat.GetTexture("_MaskMap") : null;
                    for (int part = 0; part < filter.sharedMesh.subMeshCount; part++)
                        Cast(filter.sharedMesh, r.localToWorldMatrix, part, mask);
                }
            }
            sceneRoots.Clear();
            casters.Clear();
            growth.CastCanopy(Cast);
            Graphics.ExecuteCommandBuffer(cmd);
            Shader.SetGlobalTexture("_ShelfSunHeight", sunlight);
        }
        finally { CommandBufferPool.Release(cmd); }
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
        Vector3 eye = cam.transform.position;
        GeometryUtility.CalculateFrustumPlanes(cam, planes);
        foreach (Chunk chunk in chunks)
        {
            float d2 = chunk.bounds.SqrDistance(eye);
            if (d2 > DrawRange * DrawRange || !GeometryUtility.TestPlanesAABB(planes, chunk.bounds))
                continue;
            Mesh mesh = d2 < DetailRange * DetailRange ? chunk.full : chunk.distant;
            Graphics.RenderMesh(parameters, mesh, 0, Matrix4x4.identity);
        }
        growth.Draw(cam, planes);
    }

    public void Dispose()
    {
        if (sunlight)
        {
            Shader.SetGlobalTexture("_ShelfSunHeight", null);
            sunlight.Release();
            Release(sunlight);
        }
        if (collisionRoot)
        {
            collisionRoot.SetActive(false);
            Release(collisionRoot);
        }
        foreach (Chunk chunk in chunks)
        {
            Release(chunk.full);
            Release(chunk.distant);
        }
        chunks.Clear();
    }

    static void Release(UnityEngine.Object item)
    {
        if (!item) return;
        if (Application.isPlaying) UnityEngine.Object.Destroy(item);
        else UnityEngine.Object.DestroyImmediate(item);
    }

    // Scratch buffers are shared by all floor tiles. A gallery instead loops its
    // rows around the outside, both portals and the underside, with no seam.
    sealed class Grid
    {
        public readonly Vector3[] position, normal;
        public readonly Color32[] visibility;
        readonly int columns;
        readonly int[] triangles, coarseTriangles, sources;
        readonly Vector3[] coarsePosition, coarseNormal;
        readonly Color32[] coarseVisibility;

        public Grid(int width, int length, bool wrap)
        {
            columns = width + 1;
            int count = columns * (wrap ? length : length + 1);
            position = new Vector3[count];
            normal = new Vector3[count];
            visibility = new Color32[count];
            triangles = new int[6 * width * length];
            int cursor = 0;
            for (int row = 0; row < length; row++)
            {
                int next = ((row + 1) * columns) % count;
                for (int i = 0; i < width; i++)
                {
                    int a = row * columns + i, c = next + i;
                    triangles[cursor++] = a;
                    triangles[cursor++] = c;
                    triangles[cursor++] = a + 1;
                    triangles[cursor++] = a + 1;
                    triangles[cursor++] = c;
                    triangles[cursor++] = c + 1;
                }
            }

            var indices = new List<int>(triangles.Length / 4 + 12 * (width + length));
            void Face(int a, int b, int c)
            {
                indices.Add(a);
                indices.Add(b);
                indices.Add(c);
            }
            for (int row = 0; row < length; row += 2)
            {
                int next = ((row + 2) * columns) % count;
                for (int i = 0; i < width; i += 2)
                {
                    int a = row * columns + i, b = a + 2, c = next + i, d = c + 2;
                    if (wrap || (i > 0 && i + 2 < width && row > 0 && row + 2 < length))
                    {
                        Face(a, c, b);
                        Face(b, c, d);
                        continue;
                    }
                    // Keep every full-detail edge point. Fans meet the decimated
                    // interior without T-junctions regardless of the adjacent LOD.
                    int center = a + columns + 1;
                    void Fan(int from, int to, bool split)
                    {
                        if (!split) Face(center, from, to);
                        else
                        {
                            int mid = (from + to) / 2;
                            Face(center, from, mid);
                            Face(center, mid, to);
                        }
                    }
                    Fan(a, c, i == 0);
                    Fan(c, d, row + 2 == length);
                    Fan(d, b, i + 2 == width);
                    Fan(b, a, row == 0);
                }
            }
            var map = new int[count];
            var used = new List<int>(indices.Count / 6 + columns);
            for (int i = 0; i < indices.Count; i++)
            {
                int source = indices[i];
                if (map[source] == 0)
                {
                    used.Add(source);
                    map[source] = used.Count;
                }
                indices[i] = map[source] - 1;
            }
            sources = used.ToArray();
            coarseTriangles = indices.ToArray();
            coarsePosition = new Vector3[sources.Length];
            coarseNormal = new Vector3[sources.Length];
            coarseVisibility = new Color32[sources.Length];
        }

        public void CalculateWrappedNormals()
        {
            int count = position.Length;
            for (int i = 0; i < count; i++)
            {
                int col = i % columns;
                Vector3 along = position[(i + columns) % count] - position[(i + count - columns) % count];
                Vector3 across = position[col == columns - 1 ? i : i + 1] - position[col == 0 ? i : i - 1];
                normal[i] = Vector3.Cross(along, across).normalized;
            }
        }

        public Chunk Bake(GameObject owner, string name)
        {
            for (int i = 0; i < sources.Length; i++)
            {
                int source = sources[i];
                coarsePosition[i] = position[source];
                coarseNormal[i] = normal[source];
                coarseVisibility[i] = visibility[source];
            }
            var full = new Mesh
            {
                name = name, hideFlags = HideFlags.HideAndDontSave,
                vertices = position, normals = normal, colors32 = visibility, triangles = triangles
            };
            var distant = new Mesh
            {
                name = name + " (far)", hideFlags = HideFlags.HideAndDontSave,
                vertices = coarsePosition, normals = coarseNormal, colors32 = coarseVisibility, triangles = coarseTriangles
            };
            return new Chunk(owner, full, distant);
        }
    }
}
