using UnityEngine;

/// <summary>Non-interactive HUD layer. Sibling order determines composition; transitions never capture input.</summary>
[RequireComponent(typeof(CanvasGroup))]
public sealed class HudLayer : MonoBehaviour
{
    [SerializeField] HudTheme theme;
    [SerializeField] CanvasGroup group;
    float progress;
    bool visible;

    void Awake() => Show(false, true);

    internal void Show(bool show, bool instant = false)
    {
        if (!instant && show == visible) return;
        visible = show;
        if (instant)
        {
            progress = show ? 1 : 0;
            group.alpha = progress;
            transform.localScale = Vector3.one;
            enabled = false;
        }
        else enabled = true;
    }

    void Update()
    {
        float duration = visible ? theme.revealSeconds : theme.hideSeconds;
        float target = visible ? 1 : 0;
        progress = Mathf.MoveTowards(progress, target, Time.unscaledDeltaTime / duration);
        float t = Mathf.SmoothStep(0, 1, progress);
        group.alpha = t;
        transform.localScale = Vector3.one * (.94f + .06f * t);
        if (progress == target) enabled = false;
    }
}
