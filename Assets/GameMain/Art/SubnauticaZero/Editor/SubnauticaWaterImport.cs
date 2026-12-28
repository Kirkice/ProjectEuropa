#if UNITY_EDITOR
using System.IO;
using UnityEditor;
using UnityEngine;

/// <summary>
/// Configures the extracted Subnautica water data textures: data textures are linear,
/// uncompressed and repeat; multi-frame atlases stay unmipped and bilinearly filtered.
/// </summary>
public sealed class SubnauticaWaterImport : AssetPostprocessor
{
    const string Root = "Assets/GameMain/Resources/SubnauticaZero/Water/";
    const string VehicleRoot = "Assets/GameMain/Resources/SubnauticaZero/VehicleBubbles/";
    const string PrefKey = "Europa.SubnauticaWaterImport.v2";

    void OnPreprocessTexture()
    {
        if (assetPath.StartsWith(VehicleRoot))
        {
            var sheet = (TextureImporter)assetImporter;
            sheet.textureType = TextureImporterType.Default;
            sheet.sRGBTexture = true;
            sheet.alphaIsTransparency = false;
            sheet.isReadable = false;
            sheet.mipmapEnabled = true;
            sheet.wrapMode = TextureWrapMode.Clamp;
            sheet.filterMode = FilterMode.Trilinear;
            sheet.anisoLevel = 4;
            sheet.maxTextureSize = 1024;
            sheet.textureCompression = TextureImporterCompression.Uncompressed;
            sheet.npotScale = TextureImporterNPOTScale.None;
            return;
        }
        if (!assetPath.StartsWith(Root))
            return;
        var importer = (TextureImporter)assetImporter;
        string name = Path.GetFileNameWithoutExtension(assetPath);
        bool atlas = name.StartsWith("WaterDisplacementAtlas") || name.StartsWith("WaterCausticsAtlas");

        importer.textureType = TextureImporterType.Default;
        importer.sRGBTexture = false;
        importer.alphaIsTransparency = false;
        importer.isReadable = false;
        importer.mipmapEnabled = !atlas;
        importer.wrapMode = TextureWrapMode.Repeat;
        importer.filterMode = atlas ? FilterMode.Bilinear : FilterMode.Trilinear;
        importer.anisoLevel = 4;
        importer.maxTextureSize = 2048;
        importer.textureCompression = TextureImporterCompression.Uncompressed;
        importer.npotScale = TextureImporterNPOTScale.None;
    }

    [InitializeOnLoadMethod]
    static void ReimportOnce()
    {
        EditorApplication.delayCall += () =>
        {
            if (EditorPrefs.GetBool(PrefKey, false))
                return;
            ForceReimport();
            EditorPrefs.SetBool(PrefKey, true);
        };
    }

    [MenuItem("Tools/Europa/Reimport Subnautica Water Textures")]
    static void ForceReimport()
    {
        string[] folders =
        {
            Root.TrimEnd('/'),
            VehicleRoot.TrimEnd('/')
        };
        foreach (string folder in folders)
        {
            if (!AssetDatabase.IsValidFolder(folder))
                continue;
            foreach (string guid in AssetDatabase.FindAssets("t:Texture2D", new[] { folder }))
            {
                string path = AssetDatabase.GUIDToAssetPath(guid);
                AssetDatabase.ImportAsset(path, ImportAssetOptions.ForceUpdate);
            }
        }
    }
}
#endif
