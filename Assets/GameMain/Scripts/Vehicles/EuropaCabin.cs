using UnityEngine;

/// <summary>舱体原点是驾驶员眼点。四块屏幕共享网格和图集，通过属性块更新实时读数。</summary>
public sealed class EuropaCabin : MonoBehaviour
{
    [SerializeField]
    Transform yoke;
    [SerializeField]
    MeshRenderer displays;
    static readonly int Readings = Shader.PropertyToID("_Readings");
    static readonly int TopSpeed = Shader.PropertyToID("_TopSpeed");
    MaterialPropertyBlock panel;
    internal Transform Yoke => yoke;

    internal void Initialize()
    {
        panel = new MaterialPropertyBlock();
        panel.SetFloat(TopSpeed, MarsRoverDrive.MaxSpeed);
    }

    // 灯、反射探针和局部画质配置随驾驶舱预制体一起切换。
    internal void Show(bool visible) => gameObject.SetActive(visible);

    internal void Tick(MarsRoverDrive drive, float steer)
    {
        panel.SetVector(
            Readings, new Vector4(transform.eulerAngles.y, drive.Speed, drive.CabinTemperature, drive.Charge));
        displays.SetPropertyBlock(panel);
        yoke.localRotation = Quaternion.Euler(28, 0, -steer * 24);
    }
}
