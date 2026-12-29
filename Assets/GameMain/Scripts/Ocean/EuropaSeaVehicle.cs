using UnityEngine;

/// <summary>One pilot pose drives both the window view and the external hull.</summary>
public sealed class EuropaSeaVehicle : MonoBehaviour
{
    [SerializeField] Transform exterior;
    [SerializeField] float maxSpeed = 4.5f;
    [SerializeField] float acceleration = 3f;
    [SerializeField] float turnSpeed = 65f;
    [SerializeField] float verticalSpeed = 2.5f;
    [SerializeField] float lookSensitivity = 2.2f;
    [SerializeField] float boost = 2f;
    [SerializeField, Min(0.1f)] float terrainClearance = 2.35f;
    [SerializeField] float minDepthBelowSurface = 0.4f;

    public float ForwardSpeed { get; private set; }
    public bool IsUnderwater { get; private set; }
    public float WaterLevel { get; private set; }
    internal float Steering { get; private set; }
    internal float Thrust { get; private set; }

    float yaw, pitch, speed, liftSpeed;
    static readonly int OceanLevel = Shader.PropertyToID("_OceanWaterLevel");

    void Awake()
    {
        yaw = transform.eulerAngles.y;
        pitch = Mathf.DeltaAngle(0, transform.eulerAngles.x);
        WaterLevel = Shader.GetGlobalFloat(OceanLevel);
        IsUnderwater = transform.position.y < WaterLevel - minDepthBelowSurface;
    }

    internal void ShowExterior(bool visible) => exterior.gameObject.SetActive(visible);

    internal bool Orbiting => exterior.gameObject.activeSelf &&
        Cursor.lockState == CursorLockMode.Locked && Input.GetMouseButton(0);

    void OnEnable() => Cursor.lockState = CursorLockMode.Locked;

    static float Axis(KeyCode positive, KeyCode altPositive, KeyCode negative, KeyCode altNegative) =>
        (Input.GetKey(positive) || Input.GetKey(altPositive) ? 1 : 0) -
        (Input.GetKey(negative) || Input.GetKey(altNegative) ? 1 : 0);

    void Update()
    {
        if (Input.GetKeyDown(KeyCode.Escape)) Cursor.lockState = CursorLockMode.None;
        bool mouse = Cursor.lockState == CursorLockMode.Locked && !Orbiting;
        if (Cursor.lockState != CursorLockMode.Locked && Input.GetMouseButtonDown(0))
            Cursor.lockState = CursorLockMode.Locked;
        float throttle = Axis(KeyCode.W, KeyCode.UpArrow, KeyCode.S, KeyCode.DownArrow);
        float turn = Axis(KeyCode.D, KeyCode.RightArrow, KeyCode.A, KeyCode.LeftArrow);
        float lift = Axis(KeyCode.E, KeyCode.PageUp, KeyCode.Q, KeyCode.PageDown);
        float dt = Time.deltaTime;
        if (dt <= 0) return;
        float delta = turn * turnSpeed * dt;
        if (mouse)
        {
            delta += Input.GetAxis("Mouse X") * lookSensitivity;
            pitch = Mathf.Clamp(pitch - Input.GetAxis("Mouse Y") * lookSensitivity, -75, 75);
        }
        if (Input.GetKey(KeyCode.R)) pitch = Mathf.MoveTowards(pitch, 0, turnSpeed * dt);
        yaw = Mathf.Repeat(yaw + delta, 360);
        Steering = Mathf.MoveTowards(Steering, Mathf.Clamp(delta / (turnSpeed * dt), -1, 1), 5f * dt);
        Thrust = Mathf.MoveTowards(Thrust, throttle, 4f * dt);
        float power = Input.GetKey(KeyCode.LeftShift) ? boost : 1f;
        speed = Mathf.MoveTowards(speed, throttle * maxSpeed * power, acceleration * power * dt);
        liftSpeed = Mathf.MoveTowards(liftSpeed, lift * verticalSpeed * power, verticalSpeed * 4f * dt);
        Quaternion rotation = Quaternion.Euler(pitch, yaw, 0);
        Vector3 start = transform.position;
        Vector3 forward = rotation * Vector3.forward;
        Vector3 move = (forward * speed + Vector3.up * liftSpeed) * dt;
        WaterLevel = Shader.GetGlobalFloat(OceanLevel);
        move.y = Mathf.Min(move.y, WaterLevel + 0.4f - start.y);
        Vector3 position = EuropaDiveMotion.Move(start, move, terrainClearance);
        transform.SetPositionAndRotation(position, rotation);
        ForwardSpeed = Vector3.Dot(position - start, forward) / dt;
        IsUnderwater = position.y < WaterLevel - minDepthBelowSurface;
    }

    void OnDisable()
    {
        if (Cursor.lockState == CursorLockMode.Locked) Cursor.lockState = CursorLockMode.None;
    }
}
