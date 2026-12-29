using UnityEngine;

/// <summary>The pilot rig and instruments share the cabin's eye-space origin.</summary>
public sealed class EuropaDiveCabin : MonoBehaviour
{
    [SerializeField] EuropaSuit pilot;
    [SerializeField] Transform grips;
    [SerializeField] MeshRenderer panel;
    static readonly int Flight = Shader.PropertyToID("_Flight");
    MaterialPropertyBlock readings;
    EuropaGloves gloves;

    internal void Tick(EuropaSeaVehicle ship)
    {
        gloves ??= new EuropaGloves(pilot, 1f);
        readings ??= new MaterialPropertyBlock();
        grips.localRotation = Quaternion.Euler(ship.Thrust * 8, 0, -ship.Steering * 6);
        gloves.Drive(transform, grips);
        float depth = Mathf.Max(0, ship.WaterLevel - ship.transform.position.y);
        readings.SetVector(Flight, new Vector4(depth, ship.ForwardSpeed, ship.transform.eulerAngles.y, ship.Steering));
        panel.SetPropertyBlock(readings);
    }
}
