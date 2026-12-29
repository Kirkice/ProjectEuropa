using UnityEngine;

/// <summary>The authored pose is the start and tangent of a closed swimming route.</summary>
public sealed class EuropaReefSwimmer : MonoBehaviour
{
    [SerializeField, Min(0.1f)] float radius = 3f;
    [SerializeField, Min(0.01f)] float speed = 0.6f;
    [SerializeField] float verticalTravel = 0.18f;
    [SerializeField] bool drift;

    Vector3 start;
    Quaternion heading;
    float phase, initialRise, angularSpeed;

    void Awake()
    {
        start = transform.localPosition;
        heading = transform.localRotation;
        phase = start.x * 1.7f + start.z * 0.63f;
        initialRise = verticalTravel * Mathf.Sin(phase);
        angularSpeed = speed / radius;
    }

    void Update()
    {
        float t = Time.time;
        float angle = t * angularSpeed;
        float frequency = drift ? 0.64f : 0.38f;
        float beat = t * frequency + phase;
        float rise = verticalTravel * Mathf.Sin(beat) - initialRise;
        float x = Mathf.Cos(angle), z = Mathf.Sin(angle);
        var offset = new Vector3(radius * (1f - x), rise, radius * z);
        Quaternion rotation = heading;
        if (!drift)
        {
            var tangent = new Vector3(speed * z, verticalTravel * frequency * Mathf.Cos(beat), speed * x);
            rotation *= Quaternion.LookRotation(tangent);
        }
        transform.SetLocalPositionAndRotation(start + heading * offset, rotation);
    }
}
