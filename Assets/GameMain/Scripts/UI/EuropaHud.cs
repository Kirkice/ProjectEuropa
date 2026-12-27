using TMPro;
using UnityEngine;
using UnityEngine.UI;
using Prompt = HudPrompts.Prompt;

/// <summary>Presentation only. Gameplay owns the suit reserve, vehicle state and wake-up timeline.</summary>
[DisallowMultipleComponent]
public sealed class EuropaHud : MonoBehaviour
{
    internal enum Signal { None, Offline, Restart, Purge, Online, LowHeat, Reserve }
    [SerializeField] HudTheme theme;
    [SerializeField] HudLayer telemetry, interaction;
    [SerializeField] HudGraphic panel, dial;
    [SerializeField] TMP_Text percent, title, detail;
    [SerializeField] HudBeacon beacon;
    [SerializeField] HudPrompts prompts;
    [SerializeField] Image curtain;
    Signal current;
    int displayed = -1;
    float trail;

    void Awake()
    {
        theme.Style(percent, theme.readout, theme.ink, 0);
        theme.Style(title, theme.heading, theme.ink, 0);
        theme.Style(detail, theme.caption, theme.ink, 0);
        curtain.enabled = false;
    }

    internal void Fade(float opacity)
    {
        telemetry.Show(false, true);
        interaction.Show(false, true);
        beacon.Hide(true);
        current = Signal.None;
        curtain.enabled = true;
        curtain.color = new Color(0, 0, 0, opacity);
    }

    internal void Present(Signal signal, float level, Prompt prompt, Vector3? target = null, float metres = 0)
    {
        curtain.enabled = false;
        interaction.Show(prompt != Prompt.None);
        if (prompt != Prompt.None) prompts.Display(prompt);
        if (target.HasValue) beacon.Locate(target.Value, metres);
        else beacon.Hide(false);
        telemetry.Show(signal != Signal.None);
        if (signal == Signal.None)
        {
            current = signal;
            return;
        }
        if (current != signal)
        {
            if (current == Signal.None || current == Signal.Online) trail = level;
            current = signal;
            SetSignal(signal);
        }
        int value = Mathf.RoundToInt(level * 100);
        if (displayed != value)
        {
            displayed = value;
            percent.SetText("{0}<size=62%>%</size>", value);
        }
        if (trail != level)
        {
            trail = Mathf.Lerp(trail, level, 1 - Mathf.Exp(-Time.unscaledDeltaTime * 4));
            if (Mathf.Abs(trail - level) < .001f) trail = level;
        }
        var symbol = signal is Signal.LowHeat or Signal.Reserve ? HudGraphic.Shape.Thermal : HudGraphic.Shape.System;
        dial.SetDisplay(symbol, level, trail);
    }

    void SetSignal(Signal signal)
    {
        Color tint = signal switch
        {
            Signal.Offline or Signal.Reserve => theme.danger,
            Signal.LowHeat => theme.amber,
            _ => theme.ice
        };
        dial.color = panel.color = title.color = tint;
        title.text = signal switch
        {
            Signal.LowHeat => "Low heat",
            Signal.Reserve => "Reserve power",
            _ => "Life support"
        };
        detail.text = signal switch
        {
            Signal.Offline => "System offline",
            Signal.Restart => "Restarting",
            Signal.Purge => "Clearing visor",
            Signal.Online => "Systems online",
            Signal.Reserve => "Walking only",
            _ => "Return to rover"
        };
    }
}
