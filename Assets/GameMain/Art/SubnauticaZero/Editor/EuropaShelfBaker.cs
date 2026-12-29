using System.Collections.Generic;
using UnityEditor;
using UnityEngine;
using UnityEngine.SceneManagement;

// Seed the editable prefab once. There is no random spawning when the player moves.
internal sealed class EuropaShelfBaker
{
    const string Folder = "Assets/GameMain/Prefabs/World/Marine/";
    internal const string Path = Folder + "SeaMarineLife.prefab";
    const string Generated = "Shelf Habitats";
    readonly System.Random random = new(17893);
    readonly Dictionary<string, GameObject> models = new();
    readonly List<(Vector3 point, float radius)> roots = new();
    const int Size = 1024;
    const string Contacts = "Assets/GameMain/Resources/SubnauticaZero/Terrain/ShelfContact.png";
    readonly Color32[] contacts = new Color32[Size * Size];
    readonly EuropaSeaTerrain terrain;
    readonly Transform shelf;

    [MenuItem("Tools/Europa/Rebuild Shelf Habitats")]
    static void Rebuild()
    {
        if (!EditorUtility.DisplayDialog("Rebuild Shelf Habitats", "Replace the Shelf Habitats group in SeaMarineLife? This overwrites manual edits inside that group.", "Rebuild", "Cancel")) return;
        var root = PrefabUtility.LoadPrefabContents(Path);
        try
        {
            Bake(root);
            PrefabUtility.SaveAsPrefabAsset(root, Path);
        }
        finally { PrefabUtility.UnloadPrefabContents(root); }
    }

    internal static void Bake(GameObject root)
    {
        var previous = root.transform.Find(Generated);
        if (previous) Object.DestroyImmediate(previous.gameObject);
        using var terrain = new EuropaSeaTerrain(0);
        var baker = new EuropaShelfBaker(terrain, Group(root.transform, Generated));
        baker.Grow();
        baker.Populate();
        baker.SaveContacts();
    }

    EuropaShelfBaker(EuropaSeaTerrain terrain, Transform shelf)
    {
        this.terrain = terrain;
        this.shelf = shelf;
    }

    static Transform Group(Transform parent, string name)
    {
        var group = new GameObject(name);
        SceneManager.MoveGameObjectToScene(group, parent.gameObject.scene);
        group.transform.SetParent(parent, false);
        return group.transform;
    }

    Transform Spawn(string name, Transform parent, out Bounds bounds)
    {
        if (!models.TryGetValue(name, out var model))
            models.Add(name, model = AssetDatabase.LoadAssetAtPath<GameObject>(Folder + name + ".prefab"));
        var instance = (GameObject)PrefabUtility.InstantiatePrefab(model, parent);
        var renderers = instance.GetComponentsInChildren<Renderer>();
        bounds = renderers[0].bounds;
        for (int i = 1; i < renderers.Length; i++) bounds.Encapsulate(renderers[i].bounds);
        return instance.transform;
    }

    float Range(float min, float max) => Mathf.Lerp(min, max, (float)random.NextDouble());
    Vector2 Disc(float radius)
    {
        float a = Range(0, Mathf.PI * 2);
        return new Vector2(Mathf.Cos(a), Mathf.Sin(a)) * (radius * Mathf.Sqrt(Range(0,1)));
    }

    enum Cover { Grass, Coral, Kelp, Stone }
    static readonly string[] Stone = { "ReefOutcrop", "ReefBoulder", "ReefBasalt" };

    void Patch(Transform group, Vector2 center, float extent, int count, Cover kind, float size, params string[] species)
    {
        int attempts = count * 12;
        for (int i = 0; i < attempts && count > 0; i++)
        {
            Vector2 q = center + Disc(extent);
            if (!terrain.TrySurface(q.x, q.y, out var p, out var n)) continue;
            if (p.y < -48 || n.y < .44f || (p.z < -19 && Mathf.Abs(p.x) < 6)) continue;
            if (kind == Cover.Kelp && (p.y > -17 || n.y < .77f)) continue;
            if (kind == Cover.Grass && (n.y < .68f || EuropaShelf.Turf(q.x,q.y) < .54f)) continue;
            if (kind == Cover.Coral && (p.y < -25 || EuropaShelf.Turf(q.x,q.y) < .36f)) continue;
            float height = size * Range(.55f, 1.25f);
            if (kind != Cover.Stone) height = Mathf.Min(height, -p.y - 2f);
            float spacing = height * (kind == Cover.Grass ? .31f : kind == Cover.Stone ? .54f : .38f);
            if (!Free(p, spacing)) continue;
            var t = Spawn(species[random.Next(species.Length)], group, out var b);
            float scale = height / Mathf.Max(b.size.y, .57f * Mathf.Max(b.size.x, b.size.z));
            float bury = kind == Cover.Stone ? .42f : kind == Cover.Grass ? .16f : .12f;
            var up = Vector3.Slerp(Vector3.up, n, kind == Cover.Kelp ? .08f : .82f);
            var rotation = Quaternion.FromToRotation(Vector3.up, up) * Quaternion.Euler(0, Range(0,360), 0);
            Vector3 root = new Vector3(b.center.x, b.min.y + b.size.y * bury, b.center.z);
            t.localScale = Vector3.one * scale;
            t.SetPositionAndRotation(p - rotation * (root * scale), rotation);
            roots.Add((p, spacing));
            float width = Mathf.Max(b.extents.x, b.extents.z) * scale;
            Stamp(p, Mathf.Max(.31f, 1.32f * width), kind == Cover.Grass ? .56f : .87f);
            count--;
        }
    }

    // World XZ, 128 metres across. R holds contact, G the depth at the root,
    // B the softer canopy shadow. Store height premultiplied for correct mips.
    void Stamp(Vector3 p, float radius, float strength)
    {
        float cx = (p.x + 64) * 8 - .5f, cy = (p.z + 48) * 8 - .5f;
        float r = radius * 8;
        for (int y = Mathf.Max(0, Mathf.FloorToInt(cy - r)); y <= Mathf.Min(Size-1, cy + r); y++)
        for (int x = Mathf.Max(0, Mathf.FloorToInt(cx - r)); x <= Mathf.Min(Size-1, cx + r); x++)
        {
            float f = 1 - ((x-cx)*(x-cx) + (y-cy)*(y-cy)) / (r*r);
            if (f <= 0) continue;
            ref var texel = ref contacts[y * Size + x];
            float v = strength * f * f;
            if (v * 255 > texel.b)
                texel = new Color32((byte)(255 * v * f * f), (byte)(-p.y * 4 * v), (byte)(255 * v), 255);
        }
    }

    void SaveContacts()
    {
        var map = new Texture2D(Size, Size, TextureFormat.RGB24, false, true);
        try
        {
            map.SetPixels32(contacts);
            System.IO.File.WriteAllBytes(Contacts, map.EncodeToPNG());
        }
        finally { Object.DestroyImmediate(map); }
        AssetDatabase.ImportAsset(Contacts);
        var importer = (TextureImporter)AssetImporter.GetAtPath(Contacts);
        if (importer.sRGBTexture || importer.textureCompression != TextureImporterCompression.Uncompressed)
        {
            importer.sRGBTexture = false;
            importer.textureCompression = TextureImporterCompression.Uncompressed;
            importer.wrapMode = TextureWrapMode.Clamp;
            importer.SaveAndReimport();
        }
    }

    bool Free(Vector3 p, float spacing)
    {
        foreach (var other in roots)
        {
            float d = other.radius + spacing;
            if ((p - other.point).sqrMagnitude < d * d) return false;
        }
        return true;
    }

    void Grow()
    {
        var west = Group(shelf, "West - Violet Bank");
        var ridge = Group(shelf, "Tidal Arch");
        var east = Group(shelf, "East - Ribbon Basin");
        var rubble = Group(shelf, "Talus");
        foreach (var site in new Vector2[] { new(-17,-15), new(-24,4), new(-40,-28), new(-5,24), new(13,8), new(31,0), new(42,19), new(-28,46), new(58,51) })
            Patch(rubble, site, 5, 4, Cover.Stone, 1.35f, Stone);

        // One silhouette per outcrop. Keep the high point off-centre and
        // follow the bank with low skirts rather than mixing species per root.
        void Bank(Transform parent, Vector2 crest, Vector2 tail, string crown, string skirt, float height)
        {
            Patch(parent, crest, .65f, 1, Cover.Coral, height, crown);
            Patch(parent, crest + tail * .28f, 1.8f, 4, Cover.Coral, height * .61f, crown);
            Patch(parent, crest + tail * .55f, 1.6f, 9, Cover.Grass, .78f, skirt);
            Patch(parent, crest + tail, 1.35f, 12, Cover.Grass, .45f, skirt);
        }

        Bank(west, new(-12,-12), new(3.5f,1.6f), "PlantSnakeCaps", "PlantFern", 3.35f);
        Patch(west, new(-12.7f,-12.6f), 1.95f, 7, Cover.Coral, 1.32f, "CoralLamp");
        Patch(west, new(-10,-13.7f), 1.65f, 11, Cover.Grass, .64f, "GlowLettuce");
        Patch(west, new(-13,-9), 1.6f, 9, Cover.Grass, .55f, "CoralBranchingBubble");
        Bank(west, new(-18,-4), new(-3,-2), "CoralAntler", "GlowLettuce", 2.15f);
        Bank(west, new(-23,6), new(3,3), "CoralAnemoneWavy", "CoralWafer", 1.65f);
        Bank(west, new(-36.5f,-17.5f), new(-1,-2), "CoralStagHorn", "CoralShard", 1.5f);

        // Frame the two ends of the arch; keep the span and approach open.
        Bank(ridge, new(.5f,14.5f), new(-2,1), "CoralBowl", "PlantFlagon", 1.86f);
        Bank(ridge, new(14,18), new(3,-4), "CoralSeaRod", "PlantFern", 2.9f);
        Bank(ridge, new(22,-1), new(-1,2), "CoralDonut", "GlowLettuce", 1.6f);
        Bank(ridge, new(-12,33.5f), new(-1,-2), "PlantBowl", "CoralShard", 1.35f);

        // Tall fans grow on opposite banks of the basin, not down the fairway.
        foreach (var site in new Vector2[] { new(33,-14), new(48,-5), new(32,8), new(47,21), new(32,34), new(52,41) })
        {
            Patch(east, site, 4.3f, 5, Cover.Kelp, 4.3f, "PlantRedCabbage");
            Patch(east, site + new Vector2(3,2), 3.2f, 4, Cover.Kelp, 2.2f, "PlantFeeler");
            Patch(east, site - new Vector2(2,2), 2.6f, 15, Cover.Grass, .98f, "GlowLettuce");
        }
    }

    void Populate()
    {
        var shoals = Group(shelf, "Reef Schools");
        var blue = Group(shelf, "Offshore Routes");
        // Place by centre of the complete orbit instead of bunching the starting
        // poses at the window. Preserve the authored heading convention (+Z).
        void Swim(Transform parent, string species, Vector3 center, float radius, float length, float yaw)
        {
            var t = Spawn(species, parent, out var b);
            float scale = length / Mathf.Max(b.size.x, b.size.y, b.size.z);
            var facing = Quaternion.Euler(0, yaw, 0);
            t.localScale = Vector3.one * scale;
            t.SetPositionAndRotation(center - facing * Vector3.right * radius, facing);
            var swimmer = new SerializedObject(t.GetComponent<EuropaReefSwimmer>());
            swimmer.FindProperty("radius").floatValue = radius;
            swimmer.ApplyModifiedPropertiesWithoutUndo();
        }
        void School(string species, Vector3 center, int count, float radius, float length)
        {
            var group = Group(shoals, species);
            float yaw = Range(0, 360);
            for (int i = 0; i < count; i++)
            {
                Vector2 d = Disc(radius * .49f);
                var point = center + new Vector3(d.x, Range(-.54f,.54f), d.y);
                Swim(group, species, point, radius * Range(.86f,1.15f), length * Range(.75f,1.15f), yaw + Range(-36,36));
            }
        }
        School("FishBlueTang", new(-9,-4.2f,-10), 7, 2, .38f);
        School("FishGreenChromis", new(-25,-4.3f,6), 10, 2.6f, .32f);
        School("FishSardine", new(15,-7,-13), 16, 4, .33f);
        School("FishButterfly", new(17,-5,5), 5, 2.5f, .49f);
        School("FishSaddleWrasse", new(-13,-10,37), 6, 2, .54f);
        School("FishYellowtailSnapper", new(41,-13,9), 7, 4, .73f);
        School("FishSilverHerring", new(-47,-8,-22), 13, 3, .45f);
        School("ReefJellyfish", new(-30,-32,-66), 5, 4, 1.3f);
        School("FishCoelacanth", new(21,-115,-58), 3, 6, 2.1f);
        Swim(blue, "FishManta", new(23,-9,-56), 13, 5, 110);
        Swim(blue, "FishReefShark", new(-56,-7,21), 9, 2.4f, 37);
        Swim(blue, "FishHumpback", new(-92,-43,-134), 52, 27, 160);
        Swim(blue, "FishOrca", new(48,-52,-98), 25, 9, 36);
        Swim(blue, "FishSpermWhale", new(-31,-152,-202), 102, 62, 12);
        Swim(blue, "FishBaleenWhale", new(-171,-221,-119), 55, 47, 60);
        Swim(blue, "FishGreatWhite", new(32,-96,-180), 32, 6, 97);
    }
}
