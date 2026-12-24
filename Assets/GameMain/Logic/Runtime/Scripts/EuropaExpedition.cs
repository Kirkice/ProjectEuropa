using UnityEngine;
using UnityEngine.Playables;

[RequireComponent(typeof(PlayableDirector))]
public sealed class EuropaExpedition : MonoBehaviour
{
    [SerializeField] MeshCollider surface;
    [SerializeField] Transform rover, shot, port, starboard;
    [SerializeField] Transform[] trailers, axles;
    [SerializeField] GameObject suitModel;
    [SerializeField] Shader suitShader;
    [SerializeField] Shader cabinShader;
    [SerializeField] Material flightDeck;
    [SerializeField] Cubemap iceReflection, bridgeReflection;
    [SerializeField] Texture2D suitPaint, weave, visor, sealDetail;
    [SerializeField] Shader visorShader;
    EuropaHelmet helmet;
    EuropaGloves gloves;
    float headYaw, running;
    float jumpHeight, verticalSpeed;
    // Suit metres per second; a short, controlled low-gravity hop.
    const float JumpSpeed = 2.15f, Gravity = 3.6f;
    bool turning;

    enum Mode { Arrival, Walk, Climb, Drive, Descend, Stand, Deck, Sit }
    float SuitScale => .68f * convoy.Scale;
    float warmth = .22f;
    bool captured;
    EuropaCabin cabin;
    Vector3 deckEye, entryEye;
    Quaternion entryLook;
    float steering, seatBlend, seatYaw, seatPitch, departureYaw, departurePitch;
    const float SeatPitch = 7.5f, DriveFov = 70, EvaFov = 74;
    const float Restart = 4.07f, PurgeStart = 4.42f, ClearTime = 5.94f;
    // Rover-local clearance: the forward jamb starts at |x|=.267, y=2.16.
    const float AisleHalfWidth = .19f, DeckHeight = 1.97f;
    static readonly Vector3 BehindSeat = new(0,DeckHeight,.37f);
    Mode mode;
    PlayableDirector director;
    Camera view;
    int exteriorMask;
    Transform pilot;
    EuropaSuit suit;
    EuropaConvoy convoy;
    Vector3 landing;
    float yaw, pitch, distance, gait, climb, side = 1, orbit;
    bool safeExit = true;
    GUIStyle label;
    readonly GUIContent caption = new();

    void Start()
    {
        view = Camera.main;
        exteriorMask = view.cullingMask;
        convoy = new EuropaConvoy(rover, surface, trailers, axles);
        cabin = new EuropaCabin(rover, port, starboard, cabinShader, flightDeck, view, iceReflection, bridgeReflection);
        pilot = Instantiate(suitModel, transform).transform;
        pilot.name = "EVA-07";
        pilot.localScale = Vector3.one * SuitScale;
        suit = pilot.gameObject.AddComponent<EuropaSuit>();
        suit.Build(suitShader,suitPaint,weave);
        gloves = new EuropaGloves(transform,pilot,suitShader,weave,SuitScale);
        helmet = new EuropaHelmet(transform,visorShader,visor,sealDetail,SuitScale);
        pilot.gameObject.SetActive(false);
        // Keep the approach to the port door proportional to the vehicle.
        side = -1;
        Vector3 door = Door(side);
        Vector3 approach = door + (rover.forward * 15f - rover.right * 10f) * convoy.Scale;
        if (!convoy.Ground(approach, out var spawn))
            convoy.Ground(door, out spawn);
        pilot.position = spawn;
        yaw = Quaternion.LookRotation(Vector3.ProjectOnPlane(door - spawn, Vector3.up)).eulerAngles.y;
        pitch = 0;
        pilot.rotation = Quaternion.Euler(0, yaw, 0);
        view.nearClipPlane = .018f * rover.lossyScale.x;
        view.fieldOfView = EvaFov;
        director = GetComponent<PlayableDirector>();
        director.extrapolationMode = DirectorWrapMode.None;
        director.stopped += Arrive;
        director.Play();
    }

    void OnDestroy()
    {
        if (director) director.stopped -= Arrive;
        if (view) view.cullingMask = exteriorMask;
        helmet?.Dispose();
        gloves?.Dispose();
        cabin?.Dispose();
        if (captured) Capture(false);
    }

    Vector3 Door(float sign) => rover.TransformPoint(sign * 2.68f, 0, 1.89f);

    void Arrive(PlayableDirector source)
    {
        source.stopped -= Arrive;
        helmet.Clear();
        gloves.EndInspection();
        cabin.EndArrival();
        pilot.gameObject.SetActive(true);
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
        if (captured && (mode == Mode.Walk || mode == Mode.Drive || mode == Mode.Deck))
        {
            float delta = Input.GetAxis("Mouse X") * 2.2f;
            if (mode == Mode.Drive)
            {
                orbit = Mathf.Clamp(orbit + delta, -105, 105);
                pitch = Mathf.Clamp(pitch - Input.GetAxis("Mouse Y") * 2, -48, 56);
                if (Input.GetMouseButtonDown(1)) { orbit = 0; pitch = SeatPitch; }
            }
            else
            {
                yaw += delta;
                pitch = Mathf.Clamp(pitch - Input.GetAxis("Mouse Y") * 2, -85, mode == Mode.Walk ? 99 : 86);
            }
        }
        if (Input.GetKeyDown(KeyCode.F)) ChangeSeat();
        bool space = mode == Mode.Walk ? Input.GetKeyDown(KeyCode.Space) : Input.GetKey(KeyCode.Space);
        Step(move, Input.GetKeyDown(KeyCode.E), space, Input.GetKey(KeyCode.LeftShift), Mathf.Min(Time.deltaTime, .08f));
    }

    void Step(Vector2 move, bool use, bool space, bool run, float dt)
    {
        if (mode == Mode.Walk)
        {
            run &= warmth > .05f;
            float drain = run && move.sqrMagnitude > 0 ? .008f : .004f;
            warmth = Mathf.Max(0, warmth - dt * drain);
            // Let the neck lead small glances. At the limit the feet turn until
            // the torso catches up. Locomotion always follows the sight line.
            headYaw = Mathf.DeltaAngle(pilot.eulerAngles.y,yaw);
            if (Mathf.Abs(headYaw)>32) turning=true;
            if (turning || move.sqrMagnitude>.001f)
            {
                headYaw = Mathf.MoveTowards(Mathf.Clamp(headYaw,-55,55),0,dt*(turning?205:145));
                if (headYaw==0) turning=false;
            }
            pilot.rotation = Quaternion.Euler(0,yaw-headYaw,0);
            Vector3 dir = Quaternion.Euler(0,yaw,0)*new Vector3(move.x,0,move.y);
            Vector3 from = pilot.position;
            Vector3 ground = from - Vector3.up * jumpHeight;
            bool moving = false;
            if (dir.sqrMagnitude > .001f)
            {
                Vector3 next = ground + dir * ((run ? 3.8f : 1.85f) * SuitScale * dt);
                if (!convoy.Occupied(next) && convoy.Ground(next, out var feet) && Mathf.Abs(feet.y - ground.y) < .28f * convoy.Scale)
                {
                    if (jumpHeight == 0) distance += Vector3.Distance(ground, feet) / SuitScale * (move.y < 0 ? -1 : 1);
                    ground = feet;
                    moving = true;
                }
            }
            if (space && jumpHeight == 0) verticalSpeed = JumpSpeed;
            if (jumpHeight > 0 || verticalSpeed > 0)
            {
                // Integrate in world space so the arc doesn't ride over bumps in the ice.
                float y = from.y + (verticalSpeed - .5f * Gravity * dt) * SuitScale * dt;
                verticalSpeed -= Gravity * dt;
                jumpHeight = Mathf.Max(0, y - ground.y);
                if (jumpHeight == 0) verticalSpeed = 0;
            }
            if (moving || jumpHeight > 0 || from.y != ground.y)
            {
                pilot.position = ground + Vector3.up * jumpHeight;
                convoy.Footprint(ground, jumpHeight == 0);
            }
            bool stepping = moving && jumpHeight == 0;
            gait = Mathf.MoveTowards(gait, stepping ? 1 : 0, dt * 7);
            running = Mathf.MoveTowards(running,run && stepping ? 1 : 0,dt*5);
            suit.Pose(distance, gait, 0);
            side = Mathf.Sign(rover.InverseTransformPoint(pilot.position).x);
            if (use && NearDoor())
            {
                landing = pilot.position;
                entryEye = rover.InverseTransformPoint(view.transform.position);
                entryLook = Quaternion.Inverse(rover.rotation) * view.transform.rotation;
                pilot.gameObject.SetActive(false);
                convoy.Footprint(landing, false);
                mode = Mode.Climb;
            }
        }
        else if (mode == Mode.Climb || mode == Mode.Descend)
        {
            bool board = mode == Mode.Climb;
            const float threshold = .60f;
            bool inside = climb >= threshold;
            climb = Mathf.MoveTowards(climb, board ? 1 : 0, dt / (board ? 4.15f : 3.1f));
            if (inside != (climb >= threshold))
            {
                cabin.SetWindshieldVisible(!inside);
                view.cullingMask = inside ? exteriorMask : CabinMask;
            }
            // Reverse the same interlock on exit: the rail must be stowed before the leaf swings.
            float unlock = Ramp(.08f,.14f,climb)*(1-Ramp(.90f,.95f,climb));
            float open = Ramp(.14f,.315f,climb)*(1-Ramp(.725f,.90f,climb));
            float deploy = Ramp(.315f,.404f,climb)*(1-Ramp(.636f,.725f,climb));
            float power = .12f + .36f*Ramp(.12f,.27f,climb) + .52f*Ramp(.78f,.90f,climb);
            cabin.Hatch(side,unlock,open,deploy,power);
            cabin.Tick(0,warmth,0);
            if (climb == 1) TakeControls();
            if (climb == 0)
            {
                pilot.position = landing;
                pilot.gameObject.SetActive(true);
                yaw = rover.eulerAngles.y - side*90;
                BeginWalk();
            }
        }
        else
        {
            warmth = Mathf.Min(1, warmth + dt * .14f);
            if (mode == Mode.Drive)
            {
                steering = Mathf.MoveTowards(steering, move.x, dt*5);
                convoy.Drive(move.y, steering, space, dt);
                if (convoy.Speed != 0) safeExit = true;
                if (use && convoy.Speed == 0)
                {
                    safeExit = ExitPoint(side) || ExitPoint(-side);
                    if (safeExit)
                    {
                        departureYaw = orbit;
                        departurePitch = pitch;
                        entryEye = rover.InverseTransformPoint(landing + (Vector3.up*1.535f-rover.right*side*.153f)*SuitScale);
                        entryLook = Quaternion.Euler(0,-90*side,0);
                        mode = Mode.Descend;
                    }
                }
            }
            else if (mode == Mode.Deck)
            {
                Vector3 delta = Quaternion.Euler(0,yaw,0) * new Vector3(move.x,0,move.y);
                deckEye += delta * (dt * 1.95f);
                deckEye.x = Mathf.Clamp(deckEye.x,-AisleHalfWidth,AisleHalfWidth);
                deckEye.z = Mathf.Clamp(deckEye.z,-12.08f,.54f);
            }
            else
            {
                seatBlend = Mathf.MoveTowards(seatBlend, mode == Mode.Sit ? 0 : 1, dt/1.3f);
                if (seatBlend == 0)
                {
                    SetPassage(false);
                    TakeControls();
                }
                else if (seatBlend == 1)
                {
                    mode = Mode.Deck;
                    yaw = seatYaw;
                    pitch = seatPitch;
                }
            }
            cabin.Tick(convoy.Speed,warmth,steering);
        }
    }

    void TakeControls()
    {
        mode = Mode.Drive;
        orbit = steering = 0;
        pitch = SeatPitch;
        safeExit = true;
    }

    int CabinMask => exteriorMask & ~(1 << rover.gameObject.layer);

    void SetPassage(bool visible)
    {
        cabin.SetPassageVisible(visible);
        // Only the player's camera swaps the articulated skins for the rigid passage.
        view.cullingMask = visible ? CabinMask & ~(1 << trailers[0].gameObject.layer) : CabinMask;
    }

    void ChangeSeat()
    {
        if (mode == Mode.Drive && convoy.Speed == 0)
        {
            mode = Mode.Stand;
            steering = 0;
            departureYaw = orbit;
            departurePitch = pitch;
            SetPassage(true);
            deckEye = BehindSeat;
            seatYaw = 180 * side;
            seatPitch = 8;
        }
        else if (mode == Mode.Deck && deckEye.z >= -.55f)
        {
            mode = Mode.Sit;
            departureYaw = 0;
            departurePitch = SeatPitch;
            seatYaw = Mathf.DeltaAngle(0,yaw);
            seatPitch = pitch;
        }
    }

    bool NearDoor() => jumpHeight == 0 && (pilot.position - Door(side)).sqrMagnitude < 1.35f * 1.35f * convoy.Scale * convoy.Scale;

    bool ExitPoint(float sign)
    {
        if (!convoy.Ground(Door(sign), out var p) || Mathf.Abs(p.y - rover.position.y) > .55f * convoy.Scale || convoy.Occupied(p)) return false;
        landing = p;
        side = sign;
        return true;
    }

    static float Ramp(float a,float b,float t) => Mathf.SmoothStep(0,1,Mathf.InverseLerp(a,b,t));

    void HatchCamera()
    {
        float align=Ramp(0,.137f,climb), step=Ramp(.334f,.626f,climb);
        float turn=Ramp(.556f,.718f,climb), sit=Ramp(.66f,.786f,climb);
        float bob=Mathf.Sin(step*4*Mathf.PI)*.033f;
        Vector3 p=Vector3.Lerp(entryEye,new Vector3(side*2.96f,1.65f,1.89f),align);
        p.x-=side*(2.28f*step+.215f*Ramp(.566f,.656f,climb));
        // Duck below the actual lintel, then slide across the seat before the lock closes.
        p.y+=.24f*step+bob-.104f*Ramp(.46f,.552f,climb);
        p=Vector3.Lerp(p,EuropaCabin.Eye,sit);
        float nod=Ramp(.27f,.39f,climb)-Ramp(.42f,.57f,climb);
        float reach=Ramp(.36f,.475f,climb)*(1-Ramp(.51f,.6f,climb));
        float glance=Ramp(.694f,.815f,climb)*(1-Ramp(.895f,1,climb));
        Quaternion facing=Quaternion.Euler(16*nod+13*reach+SeatPitch*turn+7*Mathf.Sin(sit*Mathf.PI),
            side*(74*glance-90*(1-turn)-12*reach),side*(bob*40+4*Mathf.Sin(turn*Mathf.PI)));
        Quaternion look = Quaternion.Slerp(entryLook,facing,align);
        if (mode == Mode.Descend)
            look = Quaternion.Slerp(look,Quaternion.Euler(departurePitch,departureYaw,0),Ramp(.82f,1,climb));
        CockpitCamera(p,look,Mathf.Lerp(EvaFov,DriveFov,turn));
    }

    void CockpitCamera(Vector3 p,Quaternion q,float fov)
    {
        view.transform.SetPositionAndRotation(rover.TransformPoint(p),rover.rotation*q);
        view.fieldOfView = fov;
    }

    void LateUpdate()
    {
        if (mode == Mode.Walk || mode == Mode.Arrival)
        {
            float bob = .012f*gait*Mathf.Sin(distance*(4*Mathf.PI/.94f));
            float lean = Ramp(28,96,pitch);
            Quaternion neck = Quaternion.Euler(0,headYaw,0);
            Vector3 eye = new Vector3(0,1.535f+bob-.048f*lean,0)+neck*Vector3.forward*(.153f+.262f*lean);
            Quaternion look = neck*Quaternion.Euler(pitch,0,0);
            if (mode == Mode.Arrival)
            {
                eye += shot.localPosition;
                // Timeline: regain consciousness, catch a short breath, then exhale as the head rises.
                float t = (float)director.time;
                float closed = 1 - Ramp(.46f,1.4f,t) + Ramp(1.42f,1.58f,t) - Ramp(1.58f,1.87f,t);
                float gasp = Ramp(1.84f,2.47f,t) - Ramp(2.55f,3.3f,t);
                float exhale = Ramp(2.85f,3.93f,t);
                float purge = Ramp(PurgeStart,ClearTime,t);
                float breath = .56f*gasp + exhale;
                float inhale = Ramp(2.34f,2.87f,t) - Ramp(2.87f,3.88f,t);
                eye.y += .024f*inhale;
                look = shot.localRotation * Quaternion.Euler(.65f*gasp - 1.1f*inhale,0,0);
                if (t < ClearTime) helmet.WakeUp(t,breath,purge,closed);
                else helmet.Clear();
                // Settle into the held seated pose, then rejoin the rising Timeline shot.
                float check = Ramp(4.18f,5.36f,t) - Ramp(7.25f,8.42f,t);
                float scan = Ramp(5.55f,6.16f,t) - Ramp(6.91f,7.45f,t);
                var down = Quaternion.Euler(33 + 1.8f*Mathf.Sin(3*t),-14+7*scan,-2+3*scan);
                look = Quaternion.Slerp(look,down,check);
                if (t >= 4.4f && t < 8.1f)
                    gloves.Inspect(pilot.TransformPoint(eye),pilot.rotation*Quaternion.Euler(0,-10,0),t-4.4f);
                else gloves.Hide();
            }
            else gloves.Walk(pilot,distance,gait,running,warmth);
            view.transform.SetPositionAndRotation(pilot.TransformPoint(eye), pilot.rotation*look);
            helmet.Pose(view,cabin.SunDirection,headYaw,pitch,1);
            return;
        }
        if (mode == Mode.Climb || mode == Mode.Descend)
        {
            HatchCamera();
            if (climb < .8f) gloves.Board(view.transform,rover,side,climb);
            else gloves.Drive(rover,cabin.Yoke,Ramp(.8f,.99f,climb));
            helmet.Pose(view,cabin.SunDirection,0,0,1-Ramp(.49f,.69f,climb));
            return;
        }
        gloves.Drive(rover,cabin.Yoke,1-Ramp(0,.19f,seatBlend));
        helmet.Pose(view,Vector3.zero,0,0,0);
        if (mode == Mode.Drive)
        {
            float sway = steering * Mathf.Clamp01(Mathf.Abs(convoy.Speed)/(.8f * EuropaConvoy.MaxSpeed));
            CockpitCamera(EuropaCabin.Eye - Vector3.right*(.014f*sway),Quaternion.Euler(pitch,orbit,sway*.7f),DriveFov);
            return;
        }
        if (mode == Mode.Deck)
        {
            CockpitCamera(deckEye,Quaternion.Euler(pitch,yaw,0),76);
            return;
        }
        // Retrace the same clearance path both ways. Recenter inside the aisle
        // before passing the jamb, then move around the headrest below the roof rail.
        float rise = Ramp(0,.27f,seatBlend), back = Ramp(.25f,.7f,seatBlend);
        float turn = Ramp(.12f,1,seatBlend);
        Vector3 pos = Vector3.Lerp(EuropaCabin.Eye,BehindSeat,back);
        pos.y = Mathf.Lerp(EuropaCabin.Eye.y,DeckHeight,rise);
        pos.x = side * .35f * rise * (1-Ramp(.56f,.78f,seatBlend));
        pos = Vector3.Lerp(pos,deckEye,Ramp(.78f,1,seatBlend));
        float heading = Mathf.LerpAngle(departureYaw,seatYaw,turn);
        CockpitCamera(pos,Quaternion.Euler(Mathf.Lerp(departurePitch,seatPitch,turn),heading,0),Mathf.Lerp(DriveFov,76,back));
    }

    void OnGUI()
    {
        if (Event.current.type != EventType.Repaint) return;
        label ??= new GUIStyle(GUI.skin.label) { alignment = TextAnchor.MiddleLeft, fontStyle = FontStyle.Bold };
        float unit = Mathf.Clamp(Screen.height / 60f, 12, 30);
        label.fontSize = Mathf.RoundToInt(unit);
        bool arrival = mode == Mode.Arrival;
        float arrivalTime = arrival ? (float)director.time : 0;
        if (arrival && (arrivalTime < 1.87f || arrivalTime > 6.55f)) return;

        if (mode == Mode.Climb || mode == Mode.Descend || mode == Mode.Stand || mode == Mode.Sit) return;
        if (mode == Mode.Drive && convoy.Speed != 0 && !convoy.Blocked) return;
        if (mode == Mode.Deck || mode == Mode.Drive)
        {
            caption.text = mode == Mode.Deck
                ? deckEye.z >= -.55f ? "[ F ]   TAKE HELM" : "BRIDGE   /   FORWARD"
                : !safeExit ? "NO SAFE EXIT" : convoy.Blocked ? "UNSAFE ICE   /   REVERSE"
                : "[ F ]   LEAVE SEAT     [ E ]   DISEMBARK";
            float width = label.CalcSize(caption).x + unit*2;
            var strip = new Rect((Screen.width-width)*.5f, Screen.height-unit*3, width, unit*2);
            GUI.color = new Color(.01f,.035f,.065f,.78f);
            GUI.DrawTexture(strip,Texture2D.whiteTexture);
            GUI.color = Color.white;
            strip.x += unit;
            GUI.Label(strip,caption,label);
            return;
        }
        if (mode == Mode.Walk && pitch > 46 && captured && !NearDoor()) return;
        caption.text = mode switch
        {
            Mode.Arrival when arrivalTime < Restart => "LIFE SUPPORT OFFLINE",
            Mode.Arrival when arrivalTime < PurgeStart => "LIFE SUPPORT RESTART",
            Mode.Arrival when arrivalTime < ClearTime => "VISOR PURGE",
            Mode.Arrival => "LIFE SUPPORT ONLINE",
            _ when NearDoor() => "[ E ]   BOARD EU-07",
            _ when !captured => "CLICK TO RESUME",
            _ when warmth <= .05f => "RESERVE POWER   /   WALK ONLY",
            _ when warmth < .25f => "LOW HEAT   /   REACH EU-07",
            _ => "EVA   /   THERMAL RESERVE"
        };
        float x = (Screen.width-unit*19)*.5f;
        float y = mode == Mode.Walk && pitch > 46 ? unit*3 : Screen.height - unit*6.6f;
        float level = arrival ? Ramp(Restart,ClearTime,arrivalTime) : warmth;
        Color accent = (arrival ? arrivalTime >= Restart : warmth >= .25f) ? new Color(.36f,.88f,1) : new Color(1,.49f,.16f);
        GUI.color = new Color(.01f,.035f,.065f,.78f);
        GUI.DrawTexture(new Rect(x,y,unit*19,unit*3.65f), Texture2D.whiteTexture);
        GUI.color = Color.white;
        GUI.Label(new Rect(x+unit,y+unit*.23f,unit*17,unit*1.65f), caption, label);
        GUI.color = new Color(.22f,.34f,.42f);
        Rect meter = new Rect(x+unit,y+unit*2.55f,unit*17,unit*.22f);
        GUI.DrawTexture(meter,Texture2D.whiteTexture);
        GUI.color = accent;
        meter.width *= level;
        GUI.DrawTexture(meter,Texture2D.whiteTexture);
        GUI.color = Color.white;
        if (mode == Mode.Walk && warmth < .25f && !NearDoor())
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
    }
}
