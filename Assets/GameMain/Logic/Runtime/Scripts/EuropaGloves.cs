using UnityEngine;

// Wrists are posed in suit space, not attached to the screen. During boarding
// the active hand switches to a vehicle-space constraint on the deployed rail.
internal sealed class EuropaGloves
{
    readonly EuropaSuit suit;
    readonly Transform root, heat;
    readonly Arm left, right;
    readonly float scale;
    readonly Quaternion bind;

    sealed class Arm
    {
        public readonly Transform hand, upper, lower;
        public readonly int side;
        public readonly Quaternion handAxis;

        public Arm(Transform chest, string suffix, int side)
        {
            this.side = side;
            upper = chest.Find("Arm" + suffix);
            lower = upper.Find("Forearm" + suffix);
            hand = lower.Find("Hand" + suffix);
            // The EMU is in a T-pose. Hand targets point down local +Z.
            handAxis = Quaternion.Euler(0, -side * 90, 0);
        }
    }

    public EuropaGloves(EuropaSuit suit, float suitScale)
    {
        this.suit = suit;
        root = suit.Model;
        heat = suit.Heat;
        scale = suitScale;
        bind = suit.Bind;
        left = new Arm(suit.Chest, ".L", -1);
        right = new Arm(suit.Chest, ".R", 1);
    }

    public void SetWarmth(float warmth) => heat.localScale = new Vector3(warmth,1,1);

    public void Walk(float stride,float gait,float run)
    {
        float breath=Mathf.Sin(Time.time*1.86f);
        float phase=Mathf.Repeat(stride/.94f,1);
        suit.Walk(phase,gait,run,breath);
        float swing=Mathf.Cos(phase*2*Mathf.PI)*gait;
        Stride(left,-swing,run,breath);
        Stride(right,swing,run,breath);
    }

    void Stride(Arm arm,float swing,float run,float breath)
    {
        float lift=Mathf.Max(0,swing);
        Vector3 wrist=new(arm.side*(.365f-.093f*run),.832f+.115f*lift+.385f*run+.005f*breath,
            .118f+.274f*swing+.315f*run-.12f*swing*run);
        Place(arm,wrist,Quaternion.Euler(68-28*lift-56*run,arm.side*(-9-13*run),-arm.side*61));
    }

    public void Inspect(Vector3 eye, Quaternion facing, float time)
    {
        float Ease(float start, float end) => Mathf.SmoothStep(0, 1, Mathf.InverseLerp(start, end, time));

        // Test the right glove before bringing the left cuff across the chest.
        float lift = Ease(0, .94f) - Ease(1.68f, 2.43f);
        float spread = Ease(.44f, 1.04f) - Ease(1.15f, 1.54f);
        float flex = Ease(1.16f, 1.54f) - Ease(1.57f, 1.98f);
        float check = Ease(1.46f, 2.4f) - Ease(3.03f, 3.66f);
        float roll = Ease(1.84f, 2.54f) - Ease(2.99f, 3.52f);
        float fingers = .14f - .94f*spread + .38f*flex - .28f*check + .12f*Ease(2.6f, 3.11f);
        suit.ShowArms(eye - facing*(new Vector3(0, 1.535f, .153f)*scale), facing, fingers);

        Vector3 palm = new(.112f - .024f*spread, 1.213f + .027f*spread - .016f*flex, .478f - .031f*flex);
        Quaternion turn = Quaternion.Euler(-36 - 7*spread + 6*flex, -31 + 9*spread, -122 - 29*spread - 12*flex);
        Place(right, Vector3.Lerp(new(.365f, .832f, .118f), palm, lift),
            Quaternion.Slerp(Quaternion.Euler(68, -9, -61), turn, lift));

        float settle = Ease(2.48f, 3.07f);
        Vector3 wrist = new(-.132f + .194f*roll, 1.166f + .049f*roll - .012f*settle, .48f + .07f*roll);
        Quaternion read = Quaternion.Euler(-24 + 12*roll, 28 + 25*roll, 55 - 92*roll + 5*settle);
        Place(left, Vector3.Lerp(new(-.315f, .895f, .224f), wrist, check),
            Quaternion.Slerp(Quaternion.Euler(51, 8, 65), read, check), .065f*check);
    }

    public void Board(Transform eye,Transform vehicle,float side,float phase)
    {
        if(phase>=.59f) { Hide();return; }
        Quaternion facing=vehicle.rotation*Quaternion.Euler(0,-side*90,0);
        float reach=Mathf.SmoothStep(0,1,Mathf.InverseLerp(.35f,.48f,phase))*
            (1-Mathf.SmoothStep(0,1,Mathf.InverseLerp(.512f,.585f,phase)));
        suit.ShowArms(eye.position-facing*(new Vector3(0,1.535f,.153f)*scale),facing,reach);
        Arm active=side<0?right:left;
        Stride(side<0?left:right,0,0,0);
        Quaternion grip=Quaternion.Euler(0,-active.side*14,-active.side*90);
        Vector3 hold=root.InverseTransformPoint(vehicle.TransformPoint(EuropaCabin.Handhold(side)));
        Vector3 target=hold-grip*GripCenter;
        Vector3 rest=new(active.side*.365f,.84f,.118f);
        Vector3 shoulder=Shoulder(active.side);
        Vector3 wrist=Vector3.Lerp(rest,target,reach);
        // Lean into the final pull instead of stretching the elbow on approach.
        wrist=shoulder+Vector3.ClampMagnitude(wrist-shoulder,.64f);
        Place(active,wrist,Quaternion.Slerp(
            Quaternion.Euler(65,-active.side*9,-active.side*61),grip,reach));
    }

    public void Drive(Transform vehicle, Transform yoke, float reach)
    {
        if (reach <= 0) { Hide(); return; }
        Vector3 seat = vehicle.TransformPoint(EuropaCabin.Eye) - vehicle.rotation * (new Vector3(0,1.535f,.153f)*scale);
        suit.ShowArms(seat,vehicle.rotation,reach);
        Grip(left,yoke,reach);
        Grip(right,yoke,reach);
    }

    static readonly Vector3 GripCenter = new(0,-.048f,.078f);

    void Grip(Arm arm, Transform yoke, float reach)
    {
        int side = arm.side;
        Vector3 handle = root.InverseTransformPoint(yoke.TransformPoint(new Vector3(side*.21f,0,0)));
        // The cockpit has nonuniform scale. Follow the actual grip axis, not just its rotation.
        Vector3 axis = root.InverseTransformDirection(yoke.TransformVector(new Vector3(side*.12f,1,0))).normalized;
        // Approach from below and outside, with thumbs over the inboard switches.
        Vector3 forward = new(side*.24f,.22f,1);
        Quaternion grip = Quaternion.LookRotation(forward,axis) * Quaternion.Euler(0,0,-side*90);
        Vector3 wrist = handle - grip * GripCenter;
        Vector3 lap = new(side*.255f,1.02f,.27f);
        Place(arm,Vector3.Lerp(lap,wrist,reach),Quaternion.Slerp(Quaternion.Euler(22,0,-side*40),grip,reach));
    }

    public void Hide()
    {
        if(root.gameObject.activeSelf) root.gameObject.SetActive(false);
    }

    static Vector3 Shoulder(int side) => new(side*.205f,1.3312f,0);

    void Place(Arm arm, Vector3 wrist, Quaternion rotation, float shoulderAdvance = 0)
    {
        Vector3 shoulder = Shoulder(arm.side) + Vector3.forward * shoulderAdvance;
        Vector3 reach = wrist - shoulder;
        shoulder += reach - Vector3.ClampMagnitude(reach,.59f);
        Vector3 delta = wrist - shoulder;
        Vector3 bend = Vector3.ProjectOnPlane(new Vector3(arm.side*.55f,-1,-.62f),delta).normalized;
        Vector3 elbow = (shoulder+wrist)*.5f + bend*Mathf.Sqrt(Mathf.Max(.001f,.09f-.25f*delta.sqrMagnitude));
        Vector3 axis = Vector3.right * arm.side;
        Quaternion upper = Quaternion.FromToRotation(axis,elbow-shoulder);
        Quaternion hand = rotation * arm.handAxis;
        // Roll the cuff with the hand during inspection rather than twisting the wrist seam.
        Quaternion lower = Quaternion.FromToRotation(hand * axis,wrist-elbow) * hand;
        arm.upper.SetPositionAndRotation(root.TransformPoint(shoulder),root.rotation*upper*bind);
        arm.lower.SetPositionAndRotation(root.TransformPoint(elbow),root.rotation*lower*bind);
        arm.hand.SetPositionAndRotation(root.TransformPoint(wrist),root.rotation*hand*bind);
    }
}
