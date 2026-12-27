using UnityEngine;
using UnityEngine.Playables;
using UnityEngine.Rendering;
using Prompt = HudPrompts.Prompt;
using Signal = EuropaHud.Signal;

/// <summary>协调苏醒、步行、登车、驾驶和下车。场景对象均由 EuropaLand 的嵌套预制体提供。</summary>
[RequireComponent(typeof(PlayableDirector))]
public sealed class EuropaExpedition : MonoBehaviour
{
    [Header("World")]
    [SerializeField]
    MeshCollider surface;
    [SerializeField]
    MarsRoverDrive drive;
    [SerializeField]
    EuropaIceContact contact;
    [SerializeField]
    EuropaCabin cabin;

    [Header("Pilot and presentation")]
    [SerializeField]
    EuropaSuit astronaut;
    [SerializeField]
    Transform shot;
    [SerializeField]
    Volume arrivalVolume;
    [SerializeField]
    EuropaHud hud;

    Transform rover;
    EuropaLighting cameraLighting;
    EuropaHelmet helmet;
    EuropaGloves gloves;
    float headYaw, running;
    float jumpHeight, verticalSpeed;
    // Suit metres per second; a short, controlled low-gravity hop.
    const float JumpSpeed = 2.15f, Gravity = 3.6f;
    bool turning;

    enum Mode
    {
        Arrival,
        Walk,
        Climb,
        Drive,
        Descend
    }
    const float SuitScale = .68f * MarsRoverDrive.Scale;
    float warmth = .22f;
    bool captured;
    bool chase;
    float steering;
    const float SeatPitch = 7.5f, DriveFov = 70, EvaFov = 74;
    const float Restart = 4.07f, PurgeStart = 4.42f, ClearTime = 5.94f;
    Mode mode;
    PlayableDirector director;
    float arrivalTime;
    bool resumeArrival;
    Camera view;
    Transform pilot;
    Vector3 landing;
    float yaw, pitch, distance, gait, climb, side, orbit;
    bool safeExit = true;

    void Start()
    {
        view = Camera.main;
        rover = drive.transform;
        drive.Initialize(surface, contact);
        cameraLighting = view.GetComponent<EuropaLighting>();
        cameraLighting.SetRefraction(true);
        pilot = astronaut.transform;
        // 初始站位和朝向直接取自预制体，便于在场景中调整落点。
        yaw = pilot.eulerAngles.y;
        side = Mathf.Sign(rover.InverseTransformPoint(pilot.position).x);
        view.nearClipPlane = .018f * SuitScale;
        view.fieldOfView = EvaFov;
        director = GetComponent<PlayableDirector>();
        director.extrapolationMode = DirectorWrapMode.None;
        BindPresentation();
        director.Play();
    }

    // A script reload keeps scene references, but drops the managed rig and playable graph.
    void OnEnable()
    {
        if (!director) return; // First enable precedes Start and the suit's Awake.
        BindPresentation();
        resumeArrival = mode == Mode.Arrival;
    }

    void BindPresentation()
    {
        gloves = new EuropaGloves(astronaut, SuitScale);
        helmet = new EuropaHelmet(astronaut, view, SuitScale);
        if (mode == Mode.Arrival)
            director.stopped += Arrive;
    }

    void OnDisable()
    {
        if (director)
            director.stopped -= Arrive;
        helmet?.Dispose();
    }

    void OnDestroy()
    {
        if (captured)
            Capture(false);
    }

    Vector3 Door(float sign) => rover.TransformPoint(sign * .124f, 0, .032f);

    void Arrive(PlayableDirector source)
    {
        source.stopped -= Arrive;
        // 退出播放或卸载场景也会触发 stopped，此时相机可能已经销毁。
        if (!isActiveAndEnabled || !view)
            return;
        helmet.Clear();
        arrivalVolume.enabled = false;
        cameraLighting.SetRefraction(false);
        BeginWalk();
    }

    void BeginWalk()
    {
        mode = Mode.Walk;
        pitch = headYaw = running = gait = 0;
        turning = false;
        view.fieldOfView = EvaFov;
        Capture(true);
        pilot.rotation = Quaternion.Euler(0, yaw, 0);
        contact.Footprint(pilot.position, true);
    }

    void Capture(bool active)
    {
        captured = active;
        Cursor.lockState = active ? CursorLockMode.Locked : CursorLockMode.None;
        Cursor.visible = !active;
    }

    void Update()
    {
        if (mode == Mode.Arrival)
        {
            // Unity resets the director after OnEnable during a domain reload.
            if (resumeArrival)
            {
                resumeArrival = false;
                director.Play();
                director.time = arrivalTime;
                director.Evaluate();
            }
            if (Input.GetKeyDown(PilotKeys.Skip) || Input.GetKeyDown(KeyCode.Escape))
            {
                director.Stop();
            }
            return;
        }
        if (Input.GetKeyDown(KeyCode.Escape))
            Capture(false);
        if (Input.GetKeyDown(PilotKeys.Resume))
            Capture(true);
        Vector2 move =
            Vector2.ClampMagnitude(new Vector2(Input.GetAxisRaw("Horizontal"), Input.GetAxisRaw("Vertical")), 1);
        if (captured && (mode == Mode.Walk || mode == Mode.Drive))
        {
            float delta = Input.GetAxis("Mouse X") * 2.2f;
            if (mode == Mode.Drive)
            {
                orbit = chase ? Mathf.DeltaAngle(0, orbit + delta) : Mathf.Clamp(orbit + delta, -105, 105);
                pitch = Mathf.Clamp(pitch - Input.GetAxis("Mouse Y") * 2, chase ? 4 : -48, 56);
                if (Input.GetMouseButtonDown(1))
                    ResetLook();
            }
            else
            {
                yaw += delta;
                pitch = Mathf.Clamp(pitch - Input.GetAxis("Mouse Y") * 2, -85, 99);
            }
        }
        if (mode == Mode.Drive && Input.GetKeyDown(PilotKeys.Camera))
            SelectCamera(!chase);
        bool space = mode == Mode.Walk ? Input.GetKeyDown(KeyCode.Space) : Input.GetKey(PilotKeys.Brake);
        Step(move, Input.GetKeyDown(PilotKeys.Use), space, Input.GetKey(KeyCode.LeftShift),
            Mathf.Min(Time.deltaTime, .08f));
    }

    void Step(Vector2 move, bool use, bool space, bool run, float dt)
    {
        switch (mode)
        {
            case Mode.Walk:
                Walk(move, use, space, run, dt);
                break;
            case Mode.Climb:
            case Mode.Descend:
                Transition(dt);
                break;
            case Mode.Drive:
                Drive(move, use, space, dt);
                break;
        }
    }

    void Walk(Vector2 move, bool use, bool jump, bool run, float dt)
    {
        run &= warmth > .05f;
        float drain = run && move.sqrMagnitude > 0 ? .008f : .004f;
        warmth = Mathf.Max(0, warmth - dt * drain);
        // Let the neck lead small glances. At the limit the feet turn until
        // the torso catches up. Locomotion always follows the sight line.
        headYaw = Mathf.DeltaAngle(pilot.eulerAngles.y, yaw);
        if (Mathf.Abs(headYaw) > 32)
            turning = true;
        if (turning || move.sqrMagnitude > .001f)
        {
            headYaw = Mathf.MoveTowards(Mathf.Clamp(headYaw, -55, 55), 0, dt * (turning ? 205 : 145));
            if (headYaw == 0)
                turning = false;
        }
        pilot.rotation = Quaternion.Euler(0, yaw - headYaw, 0);
        Vector3 dir = Quaternion.Euler(0, yaw, 0) * new Vector3(move.x, 0, move.y);
        Vector3 from = pilot.position;
        Vector3 ground = from - Vector3.up * jumpHeight;
        bool moving = false;
        if (dir.sqrMagnitude > .001f)
        {
            Vector3 next = ground + dir * ((run ? 3.8f : 1.85f) * SuitScale * dt);
            if (!drive.Occupied(next) && drive.Ground(next, out var feet) &&
                Mathf.Abs(feet.y - ground.y) < .28f * MarsRoverDrive.Scale)
            {
                if (jumpHeight == 0)
                    distance += Vector3.Distance(ground, feet) / SuitScale * (move.y < 0 ? -1 : 1);
                ground = feet;
                moving = true;
            }
        }
        if (jump && jumpHeight == 0)
            verticalSpeed = JumpSpeed;
        if (jumpHeight > 0 || verticalSpeed > 0)
        {
            // Integrate in world space so the arc doesn't ride over bumps in the ice.
            float y = from.y + (verticalSpeed - .5f * Gravity * dt) * SuitScale * dt;
            verticalSpeed -= Gravity * dt;
            jumpHeight = Mathf.Max(0, y - ground.y);
            if (jumpHeight == 0)
                verticalSpeed = 0;
        }
        if (moving || jumpHeight > 0 || from.y != ground.y)
        {
            pilot.position = ground + Vector3.up * jumpHeight;
            contact.Footprint(ground, jumpHeight == 0);
        }
        bool stepping = moving && jumpHeight == 0;
        gait = Mathf.MoveTowards(gait, stepping ? 1 : 0, dt * 7);
        running = Mathf.MoveTowards(running, run && stepping ? 1 : 0, dt * 5);
        side = Mathf.Sign(rover.InverseTransformPoint(pilot.position).x);
        if (use && NearDoor())
        {
            landing = pilot.position;
            contact.Footprint(landing, false);
            mode = Mode.Climb;
        }
    }

    // 仅在遮罩最暗时切换内外模型，避免穿过车壳的画面。
    void Transition(float dt)
    {
        bool boarding = mode == Mode.Climb;
        bool inside = climb >= .5f;
        climb = Mathf.MoveTowards(climb, boarding ? 1 : 0, dt / .85f);
        if (inside != (climb >= .5f))
        {
            if (boarding)
                SelectCamera(false);
            else
            {
                drive.SetExterior(true);
                cabin.Show(false);
                cameraLighting.SetRefraction(false);
                pilot.position = landing;
                yaw = rover.eulerAngles.y - side * 90;
                pilot.rotation = Quaternion.Euler(0, yaw, 0);
                headYaw = pitch = gait = running = 0;
                view.fieldOfView = EvaFov;
            }
        }
        if (climb == 1)
            mode = Mode.Drive;
        if (climb == 0)
            BeginWalk();
    }

    void Drive(Vector2 move, bool use, bool brake, float dt)
    {
        warmth = Mathf.Min(1, warmth + dt * .14f);
        steering = Mathf.MoveTowards(steering, move.x, dt * 5);
        drive.Drive(move.y, steering, brake, dt);
        if (drive.Speed != 0)
            safeExit = true;
        else if (use)
        {
            // 优先从登车侧下车；落点被基地阻挡时再试另一侧。
            safeExit = ExitPoint(side) || ExitPoint(-side);
            if (safeExit)
            {
                steering = 0;
                drive.Drive(0, 0, true, 0);
                mode = Mode.Descend;
            }
        }
    }

    void SelectCamera(bool external)
    {
        chase = external;
        drive.SetExterior(chase);
        cabin.Show(!chase);
        cameraLighting.SetRefraction(!chase);
        view.fieldOfView = chase ? 62 : DriveFov;
        ResetLook();
    }

    void ResetLook()
    {
        orbit = 0;
        pitch = chase ? 17 : SeatPitch;
    }

    bool NearDoor() => jumpHeight == 0 && (pilot.position - Door(side)).sqrMagnitude < .095f * .095f;

    bool ExitPoint(float sign)
    {
        if (!drive.Ground(Door(sign), out var p) || Mathf.Abs(p.y - rover.position.y) > .055f || drive.Occupied(p))
            return false;
        landing = p;
        side = sign;
        return true;
    }

    static float Ramp(float a, float b, float t) => Mathf.SmoothStep(0, 1, Mathf.InverseLerp(a, b, t));

    void LateUpdate()
    {
        UpdateView();
        UpdateHud();
    }

    // 在移动和骨骼姿态更新后定位相机，避免寻车标记落后一帧。
    void UpdateView()
    {
        gloves.SetWarmth(warmth);
        if (climb < .5f)
        {
            float bob = .012f * gait * Mathf.Sin(distance * (4 * Mathf.PI / .94f));
            float lean = Ramp(28, 96, pitch);
            Quaternion neck = Quaternion.Euler(0, headYaw, 0);
            Vector3 eye =
                new Vector3(0, 1.535f + bob - .048f * lean, 0) + neck *Vector3.forward * (.153f + .262f * lean);
            Quaternion look = neck * Quaternion.Euler(pitch, 0, 0);
            if (mode == Mode.Arrival)
            {
                eye += shot.localPosition;
                // Timeline: regain consciousness, catch a short breath, then exhale as the head rises.
                float t = arrivalTime = (float)director.time;
                float closed = 1 - Ramp(.46f, 1.4f, t) + Ramp(1.42f, 1.58f, t) - Ramp(1.58f, 1.87f, t);
                float gasp = Ramp(1.84f, 2.47f, t) - Ramp(2.55f, 3.3f, t);
                float exhale = Ramp(2.85f, 3.93f, t);
                float purge = Ramp(PurgeStart, ClearTime, t);
                float breath = .56f * gasp + exhale;
                float inhale = Ramp(2.34f, 2.87f, t) - Ramp(2.87f, 3.88f, t);
                eye.y += .024f * inhale;
                look = shot.localRotation * Quaternion.Euler(.65f * gasp - 1.1f * inhale, 0, 0);
                if (t < ClearTime)
                    helmet.WakeUp(t, breath, purge, closed);
                else
                    helmet.Clear();
                // Settle into the held seated pose, then rejoin the rising Timeline shot.
                float check = Ramp(4.18f, 5.36f, t) - Ramp(7.25f, 8.42f, t);
                // Look down to the gauge just before the left forearm turns into view.
                float scan = Ramp(5.94f, 6.74f, t) - Ramp(7.47f, 8.13f, t);
                var down = Quaternion.Euler(31 + 13 * scan + .9f * Mathf.Sin(3 * t), 1 - 16 * scan, 3 - 7 * scan);
                look = Quaternion.Slerp(look, down, check);
                if (t >= 4.4f && t < 8.1f)
                    gloves.Inspect(
                        pilot.TransformPoint(eye), pilot.rotation * Quaternion.Euler(0, -10, 0), t - 4.4f);
                else
                    gloves.Hide();
            }
            else
                gloves.Walk(distance, gait, running);
            view.transform.SetPositionAndRotation(pilot.TransformPoint(eye), pilot.rotation * look);
            helmet.Pose(headYaw, pitch, 1);
            return;
        }
        helmet.Pose(0, 0, 0);
        if (chase)
        {
            gloves.Hide();
            var look = Quaternion.Euler(pitch, rover.eulerAngles.y + orbit, 0);
            var focus = rover.position + Vector3.up * .09f;
            var back = look * Vector3.back;
            float distanceToCar = .49f;
            if (surface.Raycast(new Ray(focus, back), out var hit, distanceToCar))
                distanceToCar = hit.distance - .015f;
            if (Physics.SphereCast(
                    focus, .018f, back, out hit, distanceToCar, drive.SiteMask, QueryTriggerInteraction.Ignore))
                distanceToCar = hit.distance;
            view.transform.SetPositionAndRotation(focus + back * Mathf.Max(.025f, distanceToCar), look);
            return;
        }
        cabin.Tick(drive, steering);
        gloves.Drive(cabin.transform, cabin.Yoke);
        float sway = steering * Mathf.Clamp01(Mathf.Abs(drive.Speed) / (.8f * MarsRoverDrive.MaxSpeed));
        view.transform.SetPositionAndRotation(cabin.transform.TransformPoint(Vector3.left * (.014f * sway)),
            rover.rotation * Quaternion.Euler(pitch, orbit, sway * .7f));
    }

    void UpdateHud()
    {
        if (mode == Mode.Climb || mode == Mode.Descend)
        {
            hud.Fade(1f - Ramp(.08f, .5f, Mathf.Abs(climb - .5f)));
            return;
        }

        if (mode == Mode.Arrival)
        {
            float time = arrivalTime;
            Signal system = time < 1.87f || time > 6.55f ? Signal.None
                : time < Restart ? Signal.Offline
                : time < PurgeStart ? Signal.Restart
                : time < ClearTime ? Signal.Purge : Signal.Online;
            hud.Present(system, Ramp(Restart, ClearTime, time), Prompt.None);
            return;
        }

        if (!captured)
        {
            hud.Present(Signal.None, 0, Prompt.Resume);
            return;
        }

        if (mode == Mode.Drive)
        {
            Prompt action = !safeExit ? Prompt.Unsafe
                : drive.Blocked ? Prompt.Blocked
                : drive.Speed != 0f ? (chase ? Prompt.Moving : Prompt.None)
                : chase ? Prompt.Chase : Prompt.Cockpit;
            hud.Present(Signal.None, 0, action);
            return;
        }

        bool board = NearDoor();
        if (board || pitch > 46f || warmth >= .25f)
        {
            hud.Present(Signal.None, 0, board ? Prompt.Board : Prompt.None);
            return;
        }

        Vector3 marker = view.WorldToViewportPoint(rover.position + Vector3.up * .17f);
        float metres = Vector3.Distance(pilot.position, rover.position) / MarsRoverDrive.Scale;
        hud.Present(warmth <= .05f ? Signal.Reserve : Signal.LowHeat, warmth, Prompt.None, marker, metres);
    }
}
