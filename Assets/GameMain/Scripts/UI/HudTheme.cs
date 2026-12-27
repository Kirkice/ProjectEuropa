using TMPro;
using UnityEngine;

[CreateAssetMenu(menuName = "Europa/HUD Theme")]
public sealed class HudTheme : ScriptableObject
{
    public TMP_FontAsset font;
    public Material instruments;
    public Color plate = new Color32(4, 26, 58, 255);
    public Color ink = Color.white;
    public Color ice = new Color32(118, 242, 255, 255);
    public Color amber = new Color32(255, 172, 59, 255);
    public Color danger = new Color32(255, 76, 99, 255);

    [Min(1)] public float readout = 40;
    [Min(1)] public float heading = 31;
    [Min(1)] public float caption = 23;
    [Min(1)] public float keySize = 19;
    [Min(0)] public float keySpacing = 24;
    [Min(.01f)] public float revealSeconds = .22f;
    [Min(.01f)] public float hideSeconds = .14f;

    internal void Style(TMP_Text label, float size, Color tint, float spacing = 0)
    {
        label.font = font;
        label.fontSize = size;
        label.characterSpacing = spacing;
        label.color = tint;
    }
}
