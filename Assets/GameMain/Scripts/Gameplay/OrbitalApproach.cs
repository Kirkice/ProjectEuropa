using UnityEngine;
using UnityEngine.Playables;
using UnityEngine.SceneManagement;

/// <summary>在生活舱内自由走动，确认降落后将镜头交给 OrbitApproach Timeline。</summary>
[RequireComponent(typeof(PlayableDirector))]
[DisallowMultipleComponent]
public sealed class OrbitalApproach : MonoBehaviour
{
    [Header("Living quarters")]
    [SerializeField] GameObject cabin;
    [SerializeField] CharacterController walker;
    [SerializeField] Transform dolly;
    [SerializeField] float eyeHeight = 1.57f;
    [SerializeField] float walkSpeed = 1.25f;
    [SerializeField] CanvasGroup controls;
    [SerializeField] CanvasGroup blackout;

    [Header("Descent")]
    [SerializeField] GameObject spacecraft;
    [SerializeField] GameObject orbit;
    [SerializeField] GameObject landingZone;
    [SerializeField] float surfaceCut = 13f;
    [SerializeField, Min(0.1f)] float fadeDuration = 0.75f;
    [SerializeField] string destination = "IceLand";

    enum Phase { Explore, Depart, Flight, Surface, Skip, Loading }
    Phase phase;
    PlayableDirector director;
    float yaw, pitch, elapsed;
    bool captured;

    void Start()
    {
        director = GetComponent<PlayableDirector>();
        yaw = dolly.eulerAngles.y;
        pitch = Mathf.DeltaAngle(0, dolly.eulerAngles.x);
        Capture(true);
    }

    void Capture(bool active)
    {
        captured = active;
        Cursor.lockState = active ? CursorLockMode.Locked : CursorLockMode.None;
        Cursor.visible = !active;
    }

    void OnDisable()
    {
        if (captured)
            Capture(false);
    }

    void Walk(Vector2 move, float dt)
    {
        Quaternion heading = Quaternion.Euler(0, yaw, 0);
        Vector3 direction = Vector3.ClampMagnitude(new Vector3(move.x, 0, move.y), 1);
        if (direction.sqrMagnitude > 0)
            walker.Move(heading * direction * (walkSpeed * dt));
        dolly.SetPositionAndRotation(walker.transform.position + Vector3.up * eyeHeight,
            Quaternion.Euler(pitch, yaw, 0));
    }

    void Depart(bool skip)
    {
        if (captured)
            Capture(false);
        if (director.state == PlayState.Playing)
            director.Pause();
        phase = skip ? Phase.Skip : Phase.Depart;
        controls.alpha = 0;
    }

    void Update()
    {
        if (phase == Phase.Loading || phase == Phase.Skip)
            return;
        if (Input.GetKeyDown(KeyCode.Space) || Input.GetKeyDown(KeyCode.Escape))
        {
            Depart(true);
            return;
        }
        if (phase != Phase.Explore)
            return;
        if (Input.GetKeyDown(KeyCode.E))
        {
            Depart(false);
            return;
        }

        if (Input.GetMouseButtonDown(0) && Cursor.lockState != CursorLockMode.Locked)
            Capture(true);
        if (Cursor.lockState == CursorLockMode.Locked)
        {
            yaw += Input.GetAxis("Mouse X") * 2.2f;
            pitch = Mathf.Clamp(pitch - Input.GetAxis("Mouse Y") * 2f, -85f, 85f);
        }
        Walk(new Vector2(Input.GetAxisRaw("Horizontal"), Input.GetAxisRaw("Vertical")),
            Mathf.Min(Time.deltaTime, .08f));
    }

    void LateUpdate()
    {
        if (phase == Phase.Loading)
            return;
        if (phase == Phase.Explore)
        {
            elapsed += Time.unscaledDeltaTime;
            blackout.alpha = 1f - Mathf.SmoothStep(0, 1, elapsed / fadeDuration);
            controls.alpha = Mathf.SmoothStep(0, 1, elapsed - .6f) * (1f - Mathf.SmoothStep(0, 1, elapsed - 8f));
            return;
        }
        if (phase == Phase.Depart || phase == Phase.Skip)
        {
            blackout.alpha = Mathf.MoveTowards(blackout.alpha, 1, Time.unscaledDeltaTime / fadeDuration);
            if (blackout.alpha < 1)
                return;
            if (phase == Phase.Depart)
            {
                cabin.SetActive(false);
                spacecraft.SetActive(true);
                phase = Phase.Flight;
                director.Play();
                director.Evaluate();
                return;
            }
        }
        else
        {
            float time = (float)director.time;
            if (phase == Phase.Flight && time >= surfaceCut)
            {
                phase = Phase.Surface;
                orbit.SetActive(false);
                landingZone.SetActive(true);
            }
            float remaining = (float)director.duration - time;
            float edge = Mathf.Min(time, Mathf.Min(Mathf.Abs(time - surfaceCut), remaining));
            blackout.alpha = 1f - Mathf.SmoothStep(0f, 1f, edge / fadeDuration);
            if (remaining > .01f)
                return;
        }
        blackout.alpha = 1;
        phase = Phase.Loading;
        SceneManager.LoadSceneAsync(destination, LoadSceneMode.Single);
    }
}
