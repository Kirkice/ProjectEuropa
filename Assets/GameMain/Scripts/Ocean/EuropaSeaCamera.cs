using UnityEngine;
using UnityEngine.Rendering.HighDefinition;

/// <summary>
/// Minimal free-fly camera for the Sea test scene. RMB look, WASD move, Q/E down/up, Shift boost.
/// Also enables HDRP refractive color pyramid so the ocean shader can sample SampleCameraColor().
/// </summary>
[RequireComponent(typeof(Camera))]
public sealed class EuropaSeaCamera : MonoBehaviour
{
    [SerializeField] float moveSpeed = 8f;
    [SerializeField] float boost = 4f;
    [SerializeField] float lookSensitivity = 2.2f;
    [SerializeField] float startYaw = 0f;
    [SerializeField] float startPitch = -8f;

    float yaw;
    float pitch;
    Camera view;
    static readonly int OceanLevel = Shader.PropertyToID("_OceanWaterLevel");

    void Awake()
    {
        view = GetComponent<Camera>();
        yaw = startYaw;
        pitch = startPitch;
        transform.rotation = Quaternion.Euler(pitch, yaw, 0f);

        // The ocean shader samples the HDRP color pyramid for screen-space refraction.
        var data = GetComponent<HDAdditionalCameraData>();
        if (data)
        {
            data.customRenderingSettings = true;
            data.renderingPathCustomFrameSettings.SetEnabled(FrameSettingsField.Refraction, true);
        }
    }

    void OnEnable()
    {
        if (!view)
            view = GetComponent<Camera>();
        view.depthTextureMode |= DepthTextureMode.Depth;
    }

    void Update()
    {
        if (Input.GetMouseButtonDown(1))
            Cursor.lockState = CursorLockMode.Locked;
        if (Input.GetMouseButtonUp(1))
            Cursor.lockState = CursorLockMode.None;

        if (Input.GetMouseButton(1))
        {
            yaw += Input.GetAxis("Mouse X") * lookSensitivity;
            pitch = Mathf.Clamp(pitch - Input.GetAxis("Mouse Y") * lookSensitivity, -89f, 89f);
            transform.rotation = Quaternion.Euler(pitch, yaw, 0f);
        }

        float speed = moveSpeed * (Input.GetKey(KeyCode.LeftShift) ? boost : 1f);
        Vector3 move = Vector3.zero;
        if (Input.GetKey(KeyCode.W)) move += transform.forward;
        if (Input.GetKey(KeyCode.S)) move -= transform.forward;
        if (Input.GetKey(KeyCode.D)) move += transform.right;
        if (Input.GetKey(KeyCode.A)) move -= transform.right;
        if (Input.GetKey(KeyCode.E)) move += Vector3.up;
        if (Input.GetKey(KeyCode.Q)) move -= Vector3.up;
        if (move.sqrMagnitude > 0f)
            transform.position = EuropaDiveMotion.Move(transform.position, move.normalized * (speed * Time.deltaTime), 0.62f);

        // Expose the water level for quick debugging in the inspector / status bar.
        if (view)
        {
            float level = Shader.GetGlobalFloat(OceanLevel);
            view.backgroundColor = transform.position.y < level
                ? new Color(0.02f, 0.09f, 0.11f)
                : new Color(0.03f, 0.06f, 0.12f);
        }
    }
}
