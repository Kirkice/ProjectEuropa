using UnityEngine;
using UnityEngine.Playables;

[RequireComponent(typeof(PlayableDirector))]
public sealed class EuropaExpedition : MonoBehaviour
{
    [SerializeField] MeshCollider surface;
    [SerializeField] Transform rover, shot;
    [SerializeField] GameObject suitModel;
    [SerializeField] Shader suitShader;
    [SerializeField] Texture2D suitPaint;

    enum Mode { Arrival, Walk, Climb, Drive, Descend }
    float SuitScale => .68f * convoy.Scale;
    float warmth = .22f;
    bool captured;
    float originalFov;
    Mode mode;
    PlayableDirector director;
    Camera view;
    Transform pilot;
    EuropaSuit suit;
    EuropaConvoy convoy;
    Vector3 landing;
    float yaw, pitch = 13, distance, gait, climb, side = 1, orbit, zoom = 1;
    bool safeExit = true;
    GUIStyle label;
    readonly GUIContent caption = new();
    int displayedSpeed = -1;
    string drivingHint;

    void Start()
    {
        view = Camera.main;
        originalFov = view.fieldOfView;
        convoy = new EuropaConvoy(rover, surface);
        pilot = Instantiate(suitModel, transform).transform;
        pilot.name = "EVA-07";
        pilot.localScale = Vector3.one * SuitScale;
        suit = pilot.gameObject.AddComponent<EuropaSuit>();
        suit.Paint = suitPaint;
        suit.Build(suitShader);
        pilot.gameObject.SetActive(false);
        // Wake on the lip of the fissure. The Timeline is relative to the standing eye.
        side = -1;
        Vector3 ledge = rover.position - rover.right * 3.55f + rover.forward * 5.2f;
        if (!convoy.Ground(ledge, out var spawn))
            convoy.Ground(Door(side), out spawn);
        pilot.position = spawn;
        yaw = Quaternion.LookRotation(Vector3.ProjectOnPlane(Door(side) - spawn, Vector3.up)).eulerAngles.y;
        pitch = 0;
        pilot.rotation = Quaternion.Euler(0, yaw, 0);
        view.nearClipPlane = .045f * convoy.Scale;
        view.fieldOfView = 70;
        director = GetComponent<PlayableDirector>();
        director.extrapolationMode = DirectorWrapMode.None;
        director.stopped += Arrive;
        director.Play();
    }

    void OnDestroy()
    {
        if (director) director.stopped -= Arrive;
        if (captured) Capture(false);
    }

    Vector3 Door(float sign) => rover.TransformPoint(sign * 2.68f, 0, 1.32f);

    void Arrive(PlayableDirector source)
    {
        source.stopped -= Arrive;
        pilot.gameObject.SetActive(true);
        BeginWalk();
    }

    void BeginWalk()
    {
        mode = Mode.Walk;
        pitch = 0;
        zoom = 1;
        view.fieldOfView = 70;
        Capture(true);
        pilot.rotation = Quaternion.Euler(0, yaw, 0);
        suit.Pose(distance, 0, 0);
        convoy.Footprint(pilot.position, true);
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
            if (Input.GetKeyDown(KeyCode.Space) || Input.GetKeyDown(KeyCode.Escape))
            {
                director.Stop();
            }
            return;
        }
        if (Input.GetKeyDown(KeyCode.Escape)) Capture(false);
        if (Input.GetMouseButtonDown(0)) Capture(true);
        Vector2 move = Vector2.ClampMagnitude(new Vector2(Input.GetAxisRaw("Horizontal"), Input.GetAxisRaw("Vertical")), 1);
        if (captured && (mode == Mode.Walk || (mode == Mode.Drive && Input.GetMouseButton(1))))
        {
            float delta = Input.GetAxis("Mouse X") * 3;
            if (mode == Mode.Drive) orbit += delta;
            else yaw += delta;
            float vertical = pitch - Input.GetAxis("Mouse Y") * 2;
            pitch = mode == Mode.Walk ? Mathf.Clamp(vertical, -85, 86) : Mathf.Clamp(vertical, 12, 58);
        }
        zoom = Mathf.Clamp(zoom - Input.mouseScrollDelta.y * .08f, .7f, 1.5f);
        Step(move, Input.GetKeyDown(KeyCode.E), Input.GetKey(KeyCode.Space), Input.GetKey(KeyCode.LeftShift), Mathf.Min(Time.deltaTime, .08f));
    }

    void Step(Vector2 move, bool use, bool brake, bool run, float dt)
    {
        if (mode == Mode.Walk)
        {
            run &= warmth > .05f;
            float drain = run && move.sqrMagnitude > 0 ? .008f : .004f;
            warmth = Mathf.Max(0, warmth - dt * drain);
            pilot.rotation = Quaternion.Euler(0, yaw, 0);
            Vector3 dir = pilot.rotation * new Vector3(move.x, 0, move.y);
            Vector3 from = pilot.position;
            if (dir.sqrMagnitude > .001f)
            {
                Vector3 next = from + dir * ((run ? 3.8f : 1.85f) * SuitScale * dt);
                if (!convoy.Occupied(next) && convoy.Ground(next, out var feet) && Mathf.Abs(feet.y - from.y) < .28f * convoy.Scale)
                {
                    pilot.position = feet;
                    distance += Vector3.Distance(from, feet) / SuitScale * (move.y < 0 ? -1 : 1);
                    convoy.Footprint(feet, true);
                }
            }
            gait = Mathf.MoveTowards(gait, from != pilot.position ? 1 : 0, dt * 7);
            suit.Pose(distance, gait, 0);
            side = Mathf.Sign(rover.InverseTransformPoint(pilot.position).x);
            if (use && NearDoor())
            {
                landing = pilot.position;
                yaw = rover.eulerAngles.y - side * 90;
                pitch = 10;
                zoom = 1;
                mode = Mode.Climb;
            }
        }
        else if (mode == Mode.Drive)
        {
            warmth = Mathf.Min(1, warmth + dt * .14f);
            convoy.Drive(move.y, move.x, brake, dt);
            if (convoy.Speed != 0) safeExit = true;
            if (use && convoy.Speed == 0)
            {
                safeExit = ExitPoint(side) || ExitPoint(-side);
                if (!safeExit) return;
                mode = Mode.Descend;
                view.fieldOfView = 70;
                yaw = rover.eulerAngles.y - side * 90;
                pitch = 12;
                zoom = 1;
                pilot.gameObject.SetActive(true);
                PlaceOnSteps();
            }
        }
        else
        {
            climb = Mathf.MoveTowards(climb, mode == Mode.Climb ? 1 : 0, dt / 1.15f);
            PlaceOnSteps();
            if (climb == 1)
            {
                mode = Mode.Drive;
                view.fieldOfView = originalFov;
                pilot.gameObject.SetActive(false);
                convoy.Footprint(pilot.position, false);
                orbit = 0;
                pitch = 23;
                zoom = 1;
            }
            else if (climb == 0) BeginWalk();
        }
    }

    bool NearDoor() => (pilot.position - Door(side)).sqrMagnitude < 1.35f * 1.35f * convoy.Scale * convoy.Scale;

    bool ExitPoint(float sign)
    {
        if (!convoy.Ground(Door(sign), out var p) || Mathf.Abs(p.y - rover.position.y) > .55f * convoy.Scale || convoy.Occupied(p)) return false;
        landing = p;
        side = sign;
        return true;
    }

    void PlaceOnSteps()
    {
        float t = Mathf.SmoothStep(0, 1, climb);
        Vector3 sill = rover.TransformPoint(side * 1.83f, .72f, 1.32f);
        Vector3 seat = rover.TransformPoint(side * .48f, 1.23f, 1.32f);
        pilot.position = t < .55f ? Vector3.Lerp(landing, sill, t / .55f) : Vector3.Lerp(sill, seat, (t - .55f) / .45f);
        pilot.rotation = Quaternion.Euler(0, rover.eulerAngles.y - side * (90 - 80 * t), 0);
        suit.Pose(distance + t, 1 - t, t);
        convoy.Footprint(pilot.position, t < .5f);
    }

    void LateUpdate()
    {
        if (mode != Mode.Drive)
        {
            float bob = .012f * gait * Mathf.Sin(distance * (4 * Mathf.PI / .94f));
            Vector3 eye = new Vector3(0, 1.535f + bob, .265f);
            Quaternion look = Quaternion.Euler(pitch, 0, 0);
            if (mode == Mode.Arrival)
            {
                eye += shot.localPosition;
                look = shot.localRotation;
            }
            view.transform.SetPositionAndRotation(pilot.TransformPoint(eye), pilot.rotation * look);
            return;
        }
        if (!Input.GetMouseButton(1)) orbit = Mathf.LerpAngle(orbit, 0, 1 - Mathf.Exp(-Time.deltaTime * 3));
        Quaternion angle = Quaternion.Euler(pitch, rover.eulerAngles.y + orbit, 0);
        Vector3 focus = rover.position + (Vector3.up * 1.4f - rover.forward * 2.6f) * convoy.Scale;
        Vector3 back = angle * Vector3.back;
        float length = 15 * zoom * convoy.Scale;
        if (surface.Raycast(new Ray(focus, back), out var hit, length)) length = Mathf.Max(.16f, hit.distance - .12f);
        view.transform.SetPositionAndRotation(focus + back * length, angle);
    }

    string DrivingHint()
    {
        int speed = Mathf.RoundToInt(Mathf.Abs(convoy.Speed) * 3.6f);
        if (speed != displayedSpeed)
        {
            displayedSpeed = speed;
            drivingHint = $"EU-07     {speed:00} km/h";
        }
        return drivingHint;
    }

    void OnGUI()
    {
        if (Event.current.type != EventType.Repaint) return;
        label ??= new GUIStyle(GUI.skin.label) { alignment = TextAnchor.MiddleLeft, fontStyle = FontStyle.Bold };
        float unit = Mathf.Clamp(Screen.height / 60f, 12, 30);
        label.fontSize = Mathf.RoundToInt(unit);
        if (mode == Mode.Arrival)
        {
            float t = (float)director.time;
            float blink = 1 - Mathf.SmoothStep(0, 1, (t - .22f) / 1.1f);
            blink = Mathf.Max(blink, Mathf.Clamp01(1 - Mathf.Abs(t - 1.6f) * 5));
            if (blink > 0)
            {
                GUI.color = new Color(.004f, .009f, .014f, blink);
                GUI.DrawTexture(new Rect(0, 0, Screen.width, Screen.height), Texture2D.whiteTexture);
                GUI.color = Color.white;
            }
            if (t < 2) return;
        }

        bool inside = mode == Mode.Drive;
        caption.text = mode switch
        {
            Mode.Arrival => "HEATER OFFLINE",
            Mode.Climb => "AIRLOCK   /   CYCLING",
            Mode.Descend => "EVA   /   EXTERIOR",
            Mode.Drive when convoy.Blocked => "UNSAFE ICE   /   REVERSE",
            Mode.Drive when !safeExit => "NO SAFE EXIT",
            Mode.Drive => DrivingHint(),
            _ when NearDoor() => "[ E ]   BOARD EU-07",
            _ when !captured => "CLICK TO RESUME",
            _ when warmth <= .05f => "RESERVE POWER   /   WALK ONLY",
            _ when warmth < .25f => "LOW HEAT   /   REACH EU-07",
            _ => "EVA   /   THERMAL RESERVE"
        };
        float x = unit * 2, y = Screen.height - unit * 5.5f;
        Color accent = inside || warmth >= .25f ? new Color(.36f,.88f,1) : new Color(1,.49f,.16f);
        GUI.color = new Color(.01f,.035f,.065f,.78f);
        GUI.DrawTexture(new Rect(x,y,unit*19,unit*3.65f), Texture2D.whiteTexture);
        GUI.color = Color.white;
        GUI.Label(new Rect(x+unit,y+unit*.23f,unit*17,unit*1.65f), caption, label);
        GUI.color = new Color(.22f,.34f,.42f);
        Rect meter = new Rect(x+unit,y+unit*2.55f,unit*17,unit*.22f);
        GUI.DrawTexture(meter,Texture2D.whiteTexture);
        GUI.color = accent;
        meter.width *= warmth;
        GUI.DrawTexture(meter,Texture2D.whiteTexture);
        GUI.color = Color.white;
        if (inside)
        {
            caption.text = warmth < 1 ? "SUIT HEATING" : "HEAT RESTORED";
            GUI.Label(new Rect(x+unit*20,y+unit*.23f,unit*15,unit*1.65f),caption,label);
        }
        else if (mode == Mode.Walk && warmth < .25f && !NearDoor())
        {
            Vector3 beacon = view.WorldToViewportPoint(rover.TransformPoint(side*1.3f,3.4f,1.3f));
            if (beacon.z < 0) beacon.x = beacon.x < .5f ? 1 : 0;
            float u = Mathf.Clamp(beacon.x, .08f, .92f);
            float v = beacon.z < 0 ? .5f : Mathf.Clamp(beacon.y, .18f, .88f);
            caption.text = beacon.x < .08f ? "<  EU-07" : beacon.x > .92f ? "EU-07  >" : "EU-07";
            GUI.color = new Color(.01f,.035f,.065f,.8f);
            Rect tag = new Rect(u*Screen.width-unit*2.7f,(1-v)*Screen.height-unit*2,unit*5.4f,unit*1.65f);
            GUI.DrawTexture(tag, Texture2D.whiteTexture);
            GUI.color = accent;
            tag.x += (tag.width - label.CalcSize(caption).x) * .5f;
            GUI.Label(tag,caption,label);
            GUI.color = Color.white;
        }
        if (mode == Mode.Climb || mode == Mode.Descend)
        {
            GUI.color = new Color(0, 0, 0, Mathf.InverseLerp(.54f, .87f, climb));
            GUI.DrawTexture(new Rect(0, 0, Screen.width, Screen.height), Texture2D.whiteTexture);
            GUI.color = Color.white;
        }
    }
}
