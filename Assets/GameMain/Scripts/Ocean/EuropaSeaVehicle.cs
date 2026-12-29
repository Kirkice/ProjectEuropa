using UnityEngine;

/// <summary>
/// Lightweight controllable test submersible for the Sea scene.
/// Arrow keys drive/steer, PageUp/PageDown change depth; without input it patrols slowly underwater.
/// </summary>
public sealed class EuropaSeaVehicle : MonoBehaviour
{
    [Header("Handling")]
    [SerializeField] float maxSpeed = 4.5f;
    [SerializeField] float acceleration = 3f;
    [SerializeField] float turnSpeed = 65f;
    [SerializeField] float verticalSpeed = 2.5f;
    [SerializeField, Min(0.1f)] float terrainClearance = 2.35f;

    [Header("Automatic patrol")]
    [SerializeField] bool autoPatrol = true;
    [SerializeField] float patrolSpeed = 2.2f;
    [SerializeField] float patrolTurnRate = 18f;
    [SerializeField] float patrolBob = 0.6f;
    [SerializeField] float manualHoldTime = 2.5f;
    [SerializeField] float minDepthBelowSurface = 0.4f;

    /// <summary>Signed speed along the vehicle's local forward axis.</summary>
    public float ForwardSpeed { get; private set; }
    /// <summary>True while the vehicle is below the ocean surface.</summary>
    public bool IsUnderwater { get; private set; }
    public float WaterLevel { get; private set; }

    float yaw;
    float bobPhase;
    float manualTimer;
    float patrolHeight;

    void Awake()
    {
        yaw = transform.eulerAngles.y;
        patrolHeight = transform.position.y;
        bobPhase = Random.value * Mathf.PI * 2f;
        WaterLevel = Shader.GetGlobalFloat("_OceanWaterLevel");
        IsUnderwater = transform.position.y < WaterLevel - minDepthBelowSurface;
    }

    void Update()
    {
        float dt = Time.deltaTime;
        WaterLevel = Shader.GetGlobalFloat("_OceanWaterLevel");

        bool manual = Input.GetKey(KeyCode.UpArrow) || Input.GetKey(KeyCode.DownArrow) ||
                      Input.GetKey(KeyCode.LeftArrow) || Input.GetKey(KeyCode.RightArrow) ||
                      Input.GetKey(KeyCode.PageUp) || Input.GetKey(KeyCode.PageDown);
        if (manual)
            manualTimer = manualHoldTime;
        else
            manualTimer -= dt;

        Vector3 start = transform.position;
        Vector3 target = autoPatrol && manualTimer <= 0f ? Patrol(dt) : Manual(dt);
        target.y = Mathf.Min(target.y, WaterLevel + 0.4f);
        Vector3 position = EuropaDiveMotion.Move(start, target - start, terrainClearance);
        transform.SetPositionAndRotation(position, Quaternion.Euler(0f, yaw, 0f));
        ForwardSpeed = dt > 0f ? Vector3.Dot(position - start, transform.forward) / dt : 0f;
        IsUnderwater = position.y < WaterLevel - minDepthBelowSurface;
    }

    float speed;

    Vector3 Patrol(float dt)
    {
        speed = Mathf.MoveTowards(speed, patrolSpeed, acceleration * dt);
        yaw += patrolTurnRate * dt * (patrolSpeed >= 0f ? 1f : -1f);

        Vector3 position = transform.position;
        Vector3 forward = Quaternion.Euler(0f, yaw, 0f) * Vector3.forward;
        position += forward * (speed * dt);
        float targetY = patrolHeight + Mathf.Sin(Time.time * 0.45f + bobPhase) * patrolBob;
        position.y = Mathf.MoveTowards(position.y, targetY, verticalSpeed * 0.5f * dt);
        return position;
    }

    Vector3 Manual(float dt)
    {
        float throttle = (Input.GetKey(KeyCode.UpArrow) ? 1f : 0f) - (Input.GetKey(KeyCode.DownArrow) ? 1f : 0f);
        float steer = (Input.GetKey(KeyCode.RightArrow) ? 1f : 0f) - (Input.GetKey(KeyCode.LeftArrow) ? 1f : 0f);
        float lift = (Input.GetKey(KeyCode.PageUp) ? 1f : 0f) - (Input.GetKey(KeyCode.PageDown) ? 1f : 0f);

        speed = Mathf.MoveTowards(speed, throttle * maxSpeed, acceleration * dt);
        yaw += steer * turnSpeed * dt;

        Vector3 position = transform.position;
        Vector3 forward = Quaternion.Euler(0f, yaw, 0f) * Vector3.forward;
        position += forward * (speed * dt);
        position.y += lift * verticalSpeed * dt;
        if (lift != 0f)
            patrolHeight = Mathf.Min(position.y, WaterLevel - minDepthBelowSurface);
        return position;
    }
}
