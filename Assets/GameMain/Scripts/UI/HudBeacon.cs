using TMPro;
using UnityEngine;

public sealed class HudBeacon : MonoBehaviour
{
    [SerializeField] HudTheme theme;
    [SerializeField] HudLayer layer;
    [SerializeField] RectTransform bounds;
    [SerializeField] HudGraphic plate, pin, arrow;
    [SerializeField] TMP_Text callsign, range;
    int metres = -1;

    void Awake()
    {
        theme.Style(callsign, theme.caption, theme.ice, 0);
        theme.Style(range, theme.caption, theme.ink, 0);
        plate.color = pin.color = arrow.color = theme.ice;
    }

    internal void Hide(bool instant) => layer.Show(false, instant);

    internal void Locate(Vector3 viewport, float distance)
    {
        layer.Show(true);
        int next = Mathf.CeilToInt(distance);
        if (metres != next)
        {
            metres = next;
            if (metres < 1000) range.SetText("{0} m", metres);
            else range.SetText("{0:1} km", metres * .001f);
        }

        // Project in canvas units, not normalized coordinates: a diagonal bearing must
        // point at the target on ultrawide displays too. Behind the pilot, indicate the turn.
        Vector2 size = bounds.rect.size;
        Vector2 offset = new Vector2((viewport.x - .5f) * size.x, (viewport.y - .5f) * size.y);
        Vector2 limit = size * .5f - new Vector2(124, 179);
        bool behind = viewport.z <= 0;
        if (behind) offset = new Vector2(viewport.x > .5f ? -limit.x : limit.x, 0);
        float ratio = Mathf.Max(Mathf.Abs(offset.x) / limit.x, Mathf.Abs(offset.y) / limit.y);
        bool edge = behind || ratio > 1;
        float bearing = edge ? Mathf.Atan2(offset.y, offset.x) * Mathf.Rad2Deg : -90;
        arrow.rectTransform.localRotation = Quaternion.Euler(0, 0, bearing);
        if (ratio > 1) offset /= ratio;
        // Leave room for the reserve dial and its caption when facing down the slope.
        if (offset.x < 510 - size.x * .432f)
            offset.y = Mathf.Max(offset.y, 202 - size.y * .388f);
        ((RectTransform)transform).anchoredPosition = offset;
    }
}
