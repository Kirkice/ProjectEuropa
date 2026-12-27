using TMPro;
using UnityEngine;
using Icon = HudGraphic.Shape;

// Keep the legacy Input Manager and the displayed keycaps on the same bindings.
internal static class PilotKeys
{
    internal const KeyCode Use = KeyCode.E, Camera = KeyCode.V, Brake = KeyCode.Space,
        Skip = KeyCode.Space, Resume = KeyCode.Mouse0;
}

public sealed class HudPrompts : MonoBehaviour
{
    internal enum Prompt { None, Cabin, Board, Resume, Cockpit, Chase, Moving, Blocked, Unsafe }

    [System.Serializable]
    struct Slot
    {
        public HudGraphic cap;
        public TMP_Text key, action;
    }

    [SerializeField] HudTheme theme;
    [SerializeField] Slot[] slots;
    [SerializeField] bool cabin;
    Prompt current;
    int count;

    void Awake()
    {
        foreach (Slot s in slots)
        {
            theme.Style(s.action, theme.caption, theme.ink);
            theme.Style(s.key, theme.keySize, theme.ink);
        }
        if (cabin) Display(Prompt.Cabin);
    }

    internal void Display(Prompt prompt)
    {
        if (current == prompt) return;
        current = prompt;
        count = 0;
        switch (prompt)
        {
            case Prompt.Cabin:
                Add(Icon.Move, "WASD", "Move");
                Add(Icon.Look, null, "Look");
                Add(Icon.Descend, PilotKeys.Use, "Descend");
                Add(Icon.Skip, PilotKeys.Skip, "Skip");
                break;
            case Prompt.Board: Add(Icon.Board, PilotKeys.Use, "Board rover"); break;
            case Prompt.Resume: Add(Icon.Resume, PilotKeys.Resume, "Resume"); break;
            case Prompt.Cockpit:
            case Prompt.Chase:
            case Prompt.Moving:
                Add(Icon.Camera, PilotKeys.Camera, prompt == Prompt.Cockpit ? "Chase cam" : "Cockpit");
                if (prompt == Prompt.Moving) Add(Icon.Brake, PilotKeys.Brake, "Brake");
                else Add(Icon.Exit, PilotKeys.Use, "Disembark");
                break;
            case Prompt.Blocked:
            case Prompt.Unsafe:
                Add(Icon.Warning, null, prompt == Prompt.Blocked ? "Path blocked" : "No safe exit");
                break;
        }
        float stride = theme.keySpacing + (cabin ? 112 : 150);
        for (int i = 0; i < slots.Length; i++)
        {
            Slot slot = slots[i];
            slot.cap.gameObject.SetActive(i < count);
            slot.action.gameObject.SetActive(i < count);
            if (i >= count) continue;
            // Frame the steering wheel instead of covering it with both controls.
            bool split = prompt == Prompt.Cockpit;
            Vector2 anchor = new Vector2(split ? (i == 0 ? .075f : .925f) : .5f, .5f);
            slot.cap.rectTransform.anchorMin = slot.cap.rectTransform.anchorMax = anchor;
            slot.action.rectTransform.anchorMin = slot.action.rectTransform.anchorMax = anchor;
            float x = split ? 0 : (i - .5f * (count - 1)) * stride;
            slot.cap.rectTransform.anchoredPosition = new Vector2(x, 18);
            slot.action.rectTransform.anchoredPosition = new Vector2(x, -47);
        }
    }

    void Add(Icon icon, KeyCode key, string label) =>
        Add(icon, key == KeyCode.Mouse0 ? "LMB" : key.ToString().ToUpperInvariant(), label);

    void Add(Icon icon, string glyph, string label)
    {
        Slot slot = slots[count++];
        slot.action.text = label;
        slot.action.color = icon == Icon.Warning ? theme.amber : theme.ink;
        slot.cap.color = icon == Icon.Warning ? theme.amber : theme.ice;
        slot.key.enabled = glyph != null;
        slot.key.text = glyph ?? string.Empty;
        float keyWidth = glyph == null ? 0 : Mathf.Max(34, slot.key.preferredWidth + 22);
        slot.cap.SetDisplay(icon, keyWidth / slot.cap.rectTransform.rect.width);
    }
}
