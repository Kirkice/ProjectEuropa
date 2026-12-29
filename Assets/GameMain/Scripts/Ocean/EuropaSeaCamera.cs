using UnityEngine;
using UnityEngine.Rendering.HighDefinition;

/// <summary>Sample the completed pilot pose before the ocean centres its grid on the camera.</summary>
[DefaultExecutionOrder(-50)]
[RequireComponent(typeof(Camera), typeof(HDAdditionalCameraData))]
public sealed class EuropaSeaCamera : MonoBehaviour
{
    [SerializeField] EuropaSeaVehicle vehicle;
    [SerializeField] EuropaDiveCabin cabinPrefab;
    [SerializeField, Range(70f, 100f)] float pilotFov = 84f;
    [SerializeField] Vector3 eye = new(0, .24f, .62f);
    [SerializeField] Vector3 chaseOffset = new(2.6f, 1.75f, -5.6f);
    EuropaDiveCabin cabin;
    Camera view;
    bool chase;
    float orbit;

    void Awake()
    {
        view = GetComponent<Camera>();
        view.depthTextureMode |= DepthTextureMode.Depth;
        var data = GetComponent<HDAdditionalCameraData>();
        data.customRenderingSettings = true;
        data.renderingPathCustomFrameSettings.SetEnabled(FrameSettingsField.Refraction, true);
        cabin = Instantiate(cabinPrefab, transform, false);
    }

    void OnEnable() => SetView(false);

    void OnDisable()
    {
        if (vehicle) vehicle.ShowExterior(true);
        if (cabin) cabin.gameObject.SetActive(false);
    }

    void SetView(bool external)
    {
        chase = external;
        orbit = 0;
        vehicle.ShowExterior(chase);
        cabin.gameObject.SetActive(!chase);
        view.fieldOfView = chase ? 60 : pilotFov;
    }

    void LateUpdate()
    {
        if (Input.GetKeyDown(KeyCode.V)) SetView(!chase);
        Transform hull = vehicle.transform;
        if (chase)
        {
            if (Input.GetMouseButton(0))
                orbit += Input.GetAxis("Mouse X") * 3f;
            Vector3 offset = Quaternion.AngleAxis(orbit, Vector3.up) * chaseOffset;
            Vector3 position = EuropaDiveMotion.Move(hull.position, hull.rotation * offset, .28f);
            transform.SetPositionAndRotation(position, Quaternion.LookRotation(hull.position - position, hull.up));
        }
        else
        {
            // On surfacing the horizon sits just below centre. At depth the
            // slightly lowered sightline keeps the reef ahead of the controls.
            Vector3 position = hull.TransformPoint(eye);
            float submerged = Mathf.SmoothStep(0, 1, Mathf.InverseLerp(0, 3, vehicle.WaterLevel - position.y));
            transform.SetPositionAndRotation(position, hull.rotation * Quaternion.Euler(Mathf.Lerp(-5, 8, submerged), 0, 0));
            cabin.Tick(vehicle);
        }
    }
}
