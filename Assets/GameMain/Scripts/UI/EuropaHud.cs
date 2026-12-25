using UnityEngine;
using UnityEngine.UI;

/// <summary>管理预制体中的生命维持、寻车、驾驶提示和上下车遮罩。布局由 Canvas 负责。</summary>
[DisallowMultipleComponent]
public sealed class EuropaHud : MonoBehaviour
{
    [SerializeField]
    RectTransform status;
    [SerializeField]
    Text statusLabel;
    [SerializeField]
    Image reserve;
    [SerializeField]
    RectTransform beacon;
    [SerializeField]
    Text beaconLabel;
    [SerializeField]
    RectTransform driving;
    [SerializeField]
    Text drivingLabel;
    [SerializeField]
    Image curtain;
    [SerializeField]
    Color normalColor;
    [SerializeField]
    Color warningColor;

    internal void Hide() => ShowOnly(null);

    internal void Fade(float opacity)
    {
        ShowOnly(curtain.transform);
        curtain.color = new Color(0f, 0f, 0f, opacity);
    }

    internal void ShowDriving(string message)
    {
        ShowOnly(driving);
        drivingLabel.text = message;
    }

    internal void ShowStatus(string message, float level, bool warning, bool atTop, Vector3? target)
    {
        ShowOnly(status, target.HasValue);
        if (target.HasValue)
            SetBeacon(target.Value);
        float height = atTop ? 1f : 0f;
        if (status.pivot.y != height)
        {
            status.anchorMin = status.anchorMax = status.pivot = new Vector2(0.5f, height);
            status.anchoredPosition = new Vector2(0f, atTop ? -54f : 54f);
        }
        statusLabel.text = message;
        reserve.fillAmount = level;
        reserve.color = warning ? warningColor : normalColor;
    }

    void SetBeacon(Vector3 viewport)
    {
        // 相机后方的目标投影会反向，改为沿最近的屏幕边缘指引玩家。
        if (viewport.z < 0f)
            viewport.x = viewport.x < 0.5f ? 1f : 0f;
        float x = Mathf.Clamp(viewport.x, 0.08f, 0.92f);
        float y = viewport.z < 0f ? 0.5f : Mathf.Clamp(viewport.y, 0.18f, 0.88f);
        beacon.anchorMin = beacon.anchorMax = new Vector2(x, y);
        beaconLabel.text = viewport.x < 0.08f ? "< ROVER" : viewport.x > 0.92f ? "ROVER >" : "ROVER";
    }

    void ShowOnly(Transform panel, bool showBeacon = false)
    {
        status.gameObject.SetActive(panel == status);
        driving.gameObject.SetActive(panel == driving);
        curtain.gameObject.SetActive(panel == curtain.transform);
        beacon.gameObject.SetActive(showBeacon);
    }
}
