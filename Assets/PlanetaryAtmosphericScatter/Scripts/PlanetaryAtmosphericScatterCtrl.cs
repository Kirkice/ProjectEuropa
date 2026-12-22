using System.Collections;
using System.Collections.Generic;
using UnityEngine;

public class PlanetaryAtmosphericScatterCtrl : MonoBehaviour
{
    #region public Params
    [Tooltip("开启状态.")] public bool Enable = false;
    [Tooltip("降采样等级.")] public float DownScale = 1;
    [Tooltip("大气大小.")] public float Scale = 1;
    [Tooltip("太阳.")] public Light Sun;
    [Tooltip("BetaR.")] public Vector3 BetaR = new Vector3(0.0058f, 0.0135f, 0.0331f);
    [Tooltip("MieG.")] public float MieG = 0.75f;
    [Tooltip("太阳光强度.")] public float SunIntensity = 45.0f;
    [Tooltip("地球位置.")] public Vector3 EarthPos = new Vector3(0, 0, 0);
    [Tooltip("RG.")] public float RG = 6360.0f;
    [Tooltip("RT.")] public float RT = 6580.0f;
    [Tooltip("RL.")] public float RL = 6581.0f;
    [Tooltip("HR.")] public float HR = 6.0f;
    [Tooltip("HM.")] public float HM = 36.0f;
    [Tooltip("最小视角距离.")] public float MinViewDistance = 6520.0f;
    #endregion
}
