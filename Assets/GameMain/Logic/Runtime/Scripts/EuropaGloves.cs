using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;
using static CabinMesh;

// Wrists are posed in suit space, not attached to the screen. During boarding
// the active hand switches to a vehicle-space constraint on the deployed rail.
internal sealed class EuropaGloves
{
    readonly Mesh glove, sleeve;
    Mesh openGlove;
    readonly Material fabric;
    readonly Transform root, chest, heat;
    readonly Mesh consoleMesh, meterMesh;
    readonly Arm left, right;
    readonly float scale;

    sealed class Arm
    {
        public Transform hand, upper, lower;
        public int side;
    }

    public EuropaGloves(Transform parent, Transform pilot, Shader shader, Texture2D weave, float suitScale)
    {
        scale = suitScale;
        root=new GameObject("EVA / arms").transform;
        root.SetParent(parent,false);
        root.localScale=Vector3.one*scale;
        glove = Build(false);
        sleeve = Build(true);
        fabric = new Material(shader) { name = "EVA / gauntlets" };
        fabric.SetFloat("_Equipment", 1);
        fabric.SetTexture("_Weave", weave);
        left = CreateArm(-1);
        right = CreateArm(1);
        var m=new CabinMesh();
        m.Box(new(0,-.064f,0),new(.276f,.125f,.149f),Graphite);
        m.Box(new(0,-.016f,0),new(.282f,.036f,.152f),Hull);
        m.Box(new(0,.004f,0),new(.25f,.011f,.122f),Rubber);
        m.Text("EVA / 07",new(.057f,.011f,.028f),.013f,White,90);
        m.Text("HEAT",new(-.061f,.011f,.029f),.016f,Cyan,90);
        m.Box(new(-.057f,.011f,-.011f),new(.114f,.003f,.023f),Steel);
        for(int k=1;k<10;k++)
            m.Box(new(-.114f+.0114f*k,.019f,-.011f),new(.002f,.002f,.024f),Rubber);
        for(int j=0;j<3;j++)
            m.Box(new(.032f+j*.031f,.014f,-.017f),new(.021f,.013f,.03f),j==2?Orange:Steel);
        for(int s=-1;s<=1;s+=2)
        {
            m.Box(new(s*.13f,-.032f,.002f),new(.027f,.082f,.034f),Orange);
            m.Box(new(s*.13f,.006f,.002f),new(.03f,.014f,.011f),Steel);
            m.Box(new(0,.004f,s*.066f),new(.244f,.008f,.006f),Titanium);
            for(int j=-1;j<=1;j+=2)
            {
                Vector3 p=new(s*.131f,.003f,j*.059f);
                m.Box(p,new(.012f,.004f,.012f),Graphite,0,45);
                m.Box(p+Vector3.up*.002f,new(.008f,.003f,.002f),Steel,0,45);
            }
        }
        chest=m.Bake(pilot,fabric,"EVA / life support").transform;
        chest.localScale=Vector3.one*.79f;
        consoleMesh=chest.GetComponent<MeshFilter>().sharedMesh;
        m.Box(new(.057f,0,0),new(.114f,.003f,.022f),Amber);
        heat=m.Bake(chest,fabric,"Heater reserve").transform;
        heat.localPosition=new(-.114f,.015f,-.011f);
        meterMesh=heat.GetComponent<MeshFilter>().sharedMesh;
    }

    Arm CreateArm(int side)
    {
        Transform Part(string name,Mesh mesh)
        {
            var go=new GameObject(name,typeof(MeshFilter),typeof(MeshRenderer));
            go.transform.SetParent(root,false);
            go.GetComponent<MeshFilter>().sharedMesh=mesh;
            var r=go.GetComponent<MeshRenderer>();
            r.sharedMaterial=fabric;
            r.shadowCastingMode=ShadowCastingMode.On;
            return go.transform;
        }
        var arm=new Arm{side=side,hand=Part("Glove",glove),upper=Part("Shoulder",sleeve),lower=Part("Forearm",sleeve)};
        arm.hand.localScale=new Vector3(side,1,1);
        return arm;
    }

    public void Walk(Transform body,float stride,float gait,float run,float warmth)
    {
        if(!root.gameObject.activeSelf) root.gameObject.SetActive(true);
        root.SetPositionAndRotation(body.position,body.rotation);
        float breath=Mathf.Sin(Time.time*1.86f);
        float swing=Mathf.Cos(stride*2*Mathf.PI/.94f)*gait;
        chest.localPosition=new Vector3(0,1.197f+.004f*breath,.222f+.024f*gait);
        heat.localScale=new Vector3(warmth,1,1);
        chest.localRotation=Quaternion.Euler(12+4*gait,-7*swing,0);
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

    public void Inspect(Vector3 eye,Quaternion facing,float time)
    {
        if (!openGlove)
        {
            openGlove = Build(false,true);
            left.hand.GetComponent<MeshFilter>().sharedMesh = openGlove;
            right.hand.GetComponent<MeshFilter>().sharedMesh = openGlove;
        }
        if (!root.gameObject.activeSelf) root.gameObject.SetActive(true);
        root.SetPositionAndRotation(eye-facing*(new Vector3(0,1.535f,.153f)*scale),facing);
        InspectHand(left,time);
        InspectHand(right,time-.13f);
    }

    static void InspectHand(Arm arm,float t)
    {
        float Ease(float start,float end) => Mathf.SmoothStep(0,1,Mathf.InverseLerp(start,end,t));
        float lift=Ease(0,.96f)-Ease(2.82f,3.53f);
        float turn=Ease(1.66f,2.36f);
        float s=arm.side, arc=Mathf.Sin(turn*Mathf.PI);
        Vector3 rest=new(s*.29f,.93f,.26f);
        Vector3 target=new(s*(.149f+.022f*arc),1.19f+.014f*s+.007f*Mathf.Sin(5*t),.525f-.035f*arc);
        // The palm pad faces local -Y; rotate about the finger axis, not the elbow.
        Quaternion pose=Quaternion.Euler(-54+6*arc,-s*9,-s*Mathf.Lerp(168,8,turn));
        Place(arm,Vector3.Lerp(rest,target,lift),Quaternion.Slerp(Quaternion.Euler(32,0,-s*80),pose,lift));
    }

    public void EndInspection()
    {
        if (!openGlove) return;
        left.hand.GetComponent<MeshFilter>().sharedMesh = glove;
        right.hand.GetComponent<MeshFilter>().sharedMesh = glove;
        Object.Destroy(openGlove);
        openGlove=null;
    }

    public void Board(Transform eye,Transform vehicle,float side,float phase)
    {
        if(phase>=.59f) { Hide();return; }
        if(!root.gameObject.activeSelf) root.gameObject.SetActive(true);
        Quaternion facing=vehicle.rotation*Quaternion.Euler(0,-side*90,0);
        root.SetPositionAndRotation(eye.position-facing*(new Vector3(0,1.535f,.153f)*scale),facing);
        float reach=Mathf.SmoothStep(0,1,Mathf.InverseLerp(.35f,.48f,phase))*
            (1-Mathf.SmoothStep(0,1,Mathf.InverseLerp(.512f,.585f,phase)));
        Arm active=side<0?right:left;
        Stride(side<0?left:right,0,0,0);
        Quaternion grip=Quaternion.Euler(0,-active.side*14,-active.side*90);
        Vector3 hold=root.InverseTransformPoint(vehicle.TransformPoint(EuropaCabin.Handhold(side)));
        Vector3 target=hold-grip*new Vector3(0,-.052f,.119f);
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
        if (!root.gameObject.activeSelf) root.gameObject.SetActive(true);
        Vector3 seat = vehicle.TransformPoint(EuropaCabin.Eye) - vehicle.rotation * (new Vector3(0,1.535f,.153f)*scale);
        root.SetPositionAndRotation(seat,vehicle.rotation);
        Grip(left,yoke,reach);
        Grip(right,yoke,reach);
    }

    void Grip(Arm arm, Transform yoke, float reach)
    {
        int side = arm.side;
        Vector3 handle = root.InverseTransformPoint(yoke.TransformPoint(new Vector3(side*.21f,0,0)));
        // The cockpit has nonuniform scale. Follow the actual grip axis, not just its rotation.
        Vector3 axis = root.InverseTransformDirection(yoke.TransformVector(new Vector3(side*.12f,1,0))).normalized;
        // Approach from below and outside, with thumbs over the inboard switches.
        Vector3 forward = new(-side*.64f,.22f,1);
        Quaternion grip = Quaternion.LookRotation(forward,axis) * Quaternion.Euler(0,0,-side*90);
        Vector3 wrist = handle - grip * new Vector3(0,-.049f,.131f);
        Vector3 lap = new(side*.255f,1.02f,.27f);
        Place(arm,Vector3.Lerp(lap,wrist,reach),Quaternion.Slerp(Quaternion.Euler(22,0,-side*40),grip,reach));
    }

    public void Hide()
    {
        if(root.gameObject.activeSelf) root.gameObject.SetActive(false);
    }

    static Vector3 Shoulder(int side) => new(side*.246f,1.31f,.015f);

    static void Place(Arm arm,Vector3 wrist,Quaternion rotation)
    {
        arm.hand.SetLocalPositionAndRotation(wrist,rotation);
        Vector3 shoulder=Shoulder(arm.side);
        Vector3 reach=wrist-shoulder;
        shoulder+=reach-Vector3.ClampMagnitude(reach,.60f);
        Vector3 delta=wrist-shoulder;
        Vector3 bend=Vector3.ProjectOnPlane(new Vector3(arm.side*.55f,-1,-.62f),delta).normalized;
        Vector3 elbow=(shoulder+wrist)*.5f+bend*Mathf.Sqrt(Mathf.Max(.001f,.09f-.25f*delta.sqrMagnitude));
        Link(arm.upper,shoulder,elbow,1.17f);
        Link(arm.lower,elbow,wrist,1);
    }

    static void Link(Transform part,Vector3 start,Vector3 end,float width)
    {
        Vector3 axis=end-start;
        part.SetLocalPositionAndRotation(start,Quaternion.FromToRotation(Vector3.forward,axis));
        part.localScale=new Vector3(width,width,axis.magnitude);
    }

    public void Dispose()
    {
        if(root) Object.Destroy(root.gameObject);
        Object.Destroy(consoleMesh);
        Object.Destroy(meterMesh);
        Object.Destroy(glove);
        if (openGlove) Object.Destroy(openGlove);
        Object.Destroy(sleeve);
        Object.Destroy(fabric);
    }

    static Mesh Build(bool sleeve,bool open=false)
    {
        var points = new List<Vector3>();
        var triangles = new List<int>();
        var colors = new List<Color32>();
        // Alpha separates woven insulation from the console's enamel, metal and LEDs.
        Color ivory = new(.63f,.65f,.62f,.75f), rescue = new(.39f,.021f,.015f,.75f);
        Color liner = new(.026f,.034f,.045f,.75f);
        // Rounded, flattened sections between joints, authored in metres.
        void Pad(Vector3 a, Vector3 b, float w, float h, Color color)
        {
            const int count = 12;
            Vector3 z = (b-a).normalized, y = Vector3.Cross(z,Vector3.right).normalized;
            Vector3 x = Vector3.Cross(y,z);
            for (int j=0;j<=6;j++)
            {
                float angle = (j-3)*Mathf.PI/6;
                float radius = Mathf.Sqrt(Mathf.Max(0,Mathf.Cos(angle)));
                var mid = Vector3.Lerp(a,b,.5f+.5f*Mathf.Sin(angle));
                int start = points.Count;
                for (int k=0;k<count;k++)
                {
                    float t = k*2*Mathf.PI/count;
                    points.Add(mid+radius*(x*(w*Mathf.Cos(t))+y*(h*Mathf.Sin(t))));
                    colors.Add(color);
                    if (j==0) continue;
                    int u=start+k,v=start+(k+1)%count;
                    triangles.Add(u-count); triangles.Add(v-count); triangles.Add(u);
                    triangles.Add(u); triangles.Add(v-count); triangles.Add(v);
                }
            }
        }
        void Band(float a,float b,float r,Color c) => Pad(new(0,0,a),new(0,0,b),r,r*.87f,c);
        if(sleeve)
        {
            // One continuous pressure bladder. Offset the fold crests around
            // the arm so the fabric gathers rather than forming rigid rings.
            const int sides=32, rows=36;
            for(int j=0;j<=rows;j++)
            {
                float t=(float)j/rows;
                int start=points.Count;
                for(int k=0;k<sides;k++)
                {
                    float angle=k*(2*Mathf.PI/sides);
                    float phase=31*t+1.3f*Mathf.Sin(2*angle+5*t)+.48f*Mathf.Cos(3*angle-8*t);
                    float gather=Mathf.Sin(phase)+.41f*Mathf.Sin(2*phase+.6f);
                    bool seam=k%16==0;
                    float radius=.083f-.006f*t+.0037f*gather+(seam?.002f:0);
                    points.Add(new(radius*Mathf.Cos(angle),radius*.87f*Mathf.Sin(angle),.035f+.795f*t));
                    colors.Add(seam ? new Color(.36f,.37f,.36f,.75f) : ivory);
                    if(j==0) continue;
                    int u=start+k,v=start+(k+1)%sides;
                    triangles.Add(u-sides); triangles.Add(v-sides); triangles.Add(u);
                    triangles.Add(u); triangles.Add(v-sides); triangles.Add(v);
                }
            }
            Band(-.2f,1.12f,.066f,liner);
            Band(-.15f,.17f,.086f,rescue);
            Band(.05f,.16f,.089f,ivory);
            Band(.732f,.91f,.083f,rescue);
            Band(.785f,.825f,.084f,Orange);
            Band(.87f,.94f,.081f,Steel);
            Band(.82f,.98f,.078f,Rubber);
            return Bake("EVA / pressure sleeve");
        }
        Band(-.089f,.025f,.069f,liner);
        Band(-.078f,-.008f,.074f,Steel);
        Band(-.069f,-.018f,.076f,rescue);
        Band(-.056f,-.047f,.077f,Orange);
        Band(-.024f,-.009f,.074f,Steel);
        Band(-.009f,.026f,.061f,Rubber);
        Pad(new(0,0,.003f),new(.003f,0,.132f),.065f,.036f,liner);
        Pad(new(0,.015f,.016f),new(0,.022f,.107f),.061f,.024f,ivory);
        Pad(new(0,.039f,.026f),new(0,.042f,.079f),.046f,.007f,rescue);
        Pad(new(0,.046f,.035f),new(0,.048f,.063f),.034f,.004f,Graphite);
        for(int k=-1;k<=1;k++)
        {
            float x=k*.016f;
            Pad(new(x-.003f,.051f,.042f),new(x+.003f,.052f,.056f),.004f,.0015f,k==1?Orange:Hull);
        }
        Color grip=new(.32f,.34f,.33f,.75f), tread=new(.13f,.15f,.16f,.75f);
        if (open)
        {
            Pad(new(0,-.021f,.01f),new(0,-.024f,.11f),.056f,.018f,ivory);
            Pad(new(0,-.034f,.016f),new(0,-.036f,.1f),.049f,.011f,grip);
            for(int k=0;k<6;k++)
            {
                float z=.033f+.0105f*k;
                for(int s=-1;s<=1;s+=2)
                    Pad(new(s*.036f,-.045f,z),new(s*.003f,-.047f,z+.009f),.0024f,.0024f,tread);
            }
            Pad(new(-.043f,-.022f,.034f),new(-.077f,-.033f,.087f),.018f,.012f,grip);
            Pad(new(-.08f,-.028f,.091f),new(-.091f,-.052f,.148f),.015f,.011f,tread);
        }
        for (int i=0;i<4;i++)
        {
            float x=(i-1.5f)*.029f, end=.16f-.006f*(i-1)*(i-1);
            Vector3 knuckle=new(x,.012f,.084f), joint=new(x*1.12f,.002f,end);
            if (open) joint.x=x*1.32f;
            Pad(knuckle,joint,.016f,.019f,liner);
            Pad(knuckle+Vector3.up*.013f,joint+new Vector3(0,.013f,-.01f),.014f,.012f,ivory);
            Pad(knuckle+new Vector3(0,.023f,.005f),knuckle+new Vector3(0,.021f,.024f),.012f,.005f,rescue);
            if (open)
            {
                Vector3 tip=new(x*1.56f,-.009f,end+.056f);
                Pad(joint-Vector3.forward*.012f,tip,.014f,.016f,liner);
                Pad(joint+Vector3.up*.009f,tip+new Vector3(0,.011f,-.013f),.013f,.009f,ivory);
                Pad(tip-new Vector3(0,.005f,.019f),tip+Vector3.forward*.004f,.014f,.013f,Rubber);
                Pad(knuckle-Vector3.up*.019f,joint-Vector3.up*.013f,.014f,.01f,grip);
                Pad(joint-Vector3.up*.012f,tip-Vector3.up*.014f,.012f,.008f,grip);
                for(int k=0;k<3;k++)
                {
                    Vector3 mark = Vector3.Lerp(joint,tip,.38f+k*.2f)-Vector3.up*.021f;
                    Pad(mark-new Vector3(.009f,0,.001f),mark+new Vector3(.009f,0,.001f),.0014f,.0015f,tread);
                }
                continue;
            }
            Pad(joint-new Vector3(0,0,.014f),new(x*1.13f,-.032f,end+.034f),.015f,.015f,liner);
            Pad(new(x*1.13f,-.019f,end+.023f),new(x,-.064f,end+.032f),.014f,.016f,Rubber);
        }
        Pad(new(-.028f,0,.036f),new(-.089f,-.012f,.096f),.025f,.024f,ivory);
        Pad(new(-.077f,-.011f,.078f),new(-.098f,-.024f,.137f),.021f,.021f,Graphite);
        Pad(new(-.092f,-.018f,.115f),new(-.091f,-.04f,.157f),.018f,.02f,Rubber);
        return Bake("EVA pressure glove");

        Mesh Bake(string name)
        {
            var mesh = new Mesh { name=name };
            mesh.SetVertices(points);
            mesh.SetColors(colors);
            mesh.SetTriangles(triangles,0);
            mesh.RecalculateNormals();
            mesh.UploadMeshData(true);
            return mesh;
        }
    }
}
