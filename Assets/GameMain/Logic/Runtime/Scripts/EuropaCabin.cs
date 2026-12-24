using UnityEngine;
using UnityEngine.Rendering.HighDefinition;
using System.Collections.Generic;
using static CabinMesh;

internal sealed class EuropaCabin
{
    public static readonly Vector3 Eye = new(0, 1.80f, 1.62f);
    public Transform Yoke => instruments.Yoke;
    readonly Transform vehicle;
    readonly GameObject aft;
    readonly MeshFilter windshield;
    bool aboard;
    readonly Material coating, exterior, lit;
    readonly Light key, fill;
    readonly EuropaLighting lighting;
    public Vector3 SunDirection => lighting.SunDirection;
    public void EndArrival() => lighting.EndArrival();
    readonly Transform[] doors, steps = new Transform[2], rails = new Transform[2],
        latches = new Transform[2], struts = new Transform[2];
    readonly EuropaInstruments instruments;
    float power = -1;
    static readonly int Power = Shader.PropertyToID("_CabinPower");

    public EuropaCabin(Transform rover, Transform port, Transform starboard, Shader shader, Material deck,
        Camera view, Cubemap iceReflection, Cubemap bridgeReflection)
    {
        vehicle = rover;
        lit = new Material(deck) { name = "EU-07 / interior panels" };
        doors = new[] { port, starboard };
        coating = new Material(shader) { name = "EU-07 / flight deck" };
        exterior = new Material(shader) { name = "EU-07 / airlocks" };
        exterior.SetFloat(Power, .56f);
        exterior.SetFloat("_Exterior", 1);
        var inside = new GameObject("EU-07 / pressurized volume").transform;
        inside.SetParent(rover, false);
        var fittings = new List<MeshRenderer>();
        var mesh = new CabinMesh();
        var bridge = new CabinMesh(fittings);
        BuildEntry(mesh);
        // Fit the cockpit to the tapered factory hull, leaving the passage behind the seat clear.
        var cockpit = new GameObject("EU-07 / cockpit").transform;
        cockpit.SetParent(inside,false);
        cockpit.localScale = new Vector3(.66f,.63f,.923f);
        cockpit.localPosition = new Vector3(0,.454f,.1f);
        Bridge(bridge);
        bridge.Bake(cockpit, coating, "Bridge");
        // Match the inner A-pillars rather than the smaller aperture in the exterior model.
        var pane = new GameObject("EU-07 / panoramic windshield",typeof(MeshFilter),typeof(MeshRenderer));
        pane.transform.SetParent(cockpit,false);
        windshield = pane.GetComponent<MeshFilter>();
        var glass = new Mesh { name = "Bridge / laminated pane" };
        glass.vertices = new Vector3[] { new(-.94f,1.58f,2.82f), new(.94f,1.58f,2.82f),
                                       new(.84f,2.68f,2.635f), new(-.84f,2.68f,2.635f) };
        glass.uv = new[] { Vector2.zero, Vector2.right, Vector2.one, Vector2.up };
        glass.triangles = new[] { 0,1,2,0,2,3 };
        glass.RecalculateNormals();
        glass.UploadMeshData(true);
        windshield.sharedMesh = glass;
        var glazing = pane.GetComponent<MeshRenderer>();
        glazing.sharedMaterial = rover.GetComponent<MeshRenderer>().sharedMaterials[1];
        glazing.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
        pane.SetActive(false);
        EuropaAft.Build(mesh);
        aft = mesh.Bake(inside, coating, "Lab and cargo");
        var passage = new MaterialPropertyBlock();
        passage.SetFloat("_Passage",1);
        aft.GetComponent<MeshRenderer>().SetPropertyBlock(passage);
        aft.transform.localScale = new Vector3(.71f,.756f,1);
        aft.transform.localPosition = new Vector3(0,.29f,.115f);
        aft.SetActive(false);
        var dash = new GameObject("EU-07 / console").transform;
        dash.SetParent(cockpit, false);
        dash.localPosition = new Vector3(0,-.14f,.075f);
        instruments = new EuropaInstruments(dash, coating, fittings);
        foreach (var renderer in fittings) renderer.sharedMaterial = lit;
        key = Lamp("Brow / task light",new(-.47f,1.99f,1.51f),new(.86f,.94f,1),1.82f);
        fill = Lamp("Seat / bounce",new(.21f,1.39f,1.27f),new(1,.92f,.82f),1.85f);
        fill.GetComponent<HDAdditionalLightData>().affectSpecular = false;
        lighting = new EuropaLighting(view,rover,key,iceReflection,bridgeReflection);
        SetPower(.12f);
        Tick(0,.22f,0);
    }

    Light Lamp(string name,Vector3 position,Color color,float range)
    {
        var go = new GameObject(name);
        go.transform.SetParent(vehicle,false);
        go.transform.localPosition=position;
        go.AddHDLight(LightType.Point);
        var lamp = go.GetComponent<Light>();
        lamp.range=range*vehicle.lossyScale.x;
        lamp.shapeRadius=.29f*vehicle.lossyScale.x;
        go.GetComponent<HDAdditionalLightData>().volumetricDimmer=0;
        lamp.shadows=LightShadows.None;
        lamp.color=color;
        lamp.enabled=false;
        return lamp;
    }

    public void Dispose()
    {
        var meshes = new System.Collections.Generic.HashSet<Mesh>();
        foreach (var filter in vehicle.GetComponentsInChildren<MeshFilter>(true))
        {
            var mat = filter.GetComponent<MeshRenderer>().sharedMaterial;
            if ((mat == coating || mat == exterior || mat == lit) && meshes.Add(filter.sharedMesh)) Object.Destroy(filter.sharedMesh);
        }
        Object.Destroy(windshield.sharedMesh);
        lighting.Dispose();
        Object.Destroy(lit);
        Object.Destroy(coating);
        Object.Destroy(exterior);
    }

    public static Vector3 Handhold(float side) => new(side*1.29f,1.665f,1.535f);

    void BuildEntry(CabinMesh m)
    {
        for (int i=0; i<2; i++)
        {
            int s = i*2-1;
            // Lock and actuator use the same hinge-local coordinates as the Blender leaf.
            m.Box(Vector3.zero,new(.041f,.072f,.171f),Graphite);
            m.Box(new(s*.022f,0,-.049f),new(.023f,.053f,.094f),Orange);
            m.Box(new(s*.034f,0,-.049f),new(.006f,.009f,.063f),Amber);
            latches[i]=m.Bake(doors[i],exterior,"Pressure lock").transform;
            latches[i].localPosition=new(s*.193f,-.113f,-1.26f);
            m.Box(new(0,0,.5f),new(.026f,.026f,1),Steel);
            m.Box(new(0,0,.175f),new(.044f,.044f,.35f),Graphite);
            m.Box(new(0,0,.35f),new(.047f,.047f,.042f),Orange);
            struts[i]=m.Bake(vehicle,exterior,"Door check").transform;
            struts[i].localPosition=new(s*.702f,2.159f,2.561f);
            for (int k=0;k<2;k++)
            {
                m.Box(new(s*(1.43f+.32f*k),.68f-.34f*k,1.32f),new(.37f,.066f,.92f),Graphite);
                m.Box(new(s*(1.62f+.32f*k),.68f-.34f*k,1.32f),new(.016f,.04f,.86f),Amber);
                for(int r=-4;r<=4;r++) m.Box(new(s*(1.43f+.32f*k),.72f-.34f*k,1.32f+r*.09f),new(.30f,.015f,.026f),Steel);
            }
            for (int edge=-1;edge<=1;edge+=2)
            {
                float z=1.32f+.40f*edge;
                m.Bar(new(s*1.12f,.887f,z),new(s*1.76f,.245f,z),.071f,Steel);
                m.Bar(new(s*1.18f,.78f,z),new(s*1.55f,.41f,z),.089f,Graphite);
                m.Box(new(s*1.17f,.86f,z),new(.14f,.13f,.13f),Orange);
            }
            steps[i] = m.Bake(vehicle,exterior,"Retracting stairs").transform;
            Vector3 grip = Handhold(s);
            m.Box(grip,new(.049f,.56f,.049f),Rubber);
            for(int j=-1;j<=1;j+=2)
            {
                m.Box(grip+Vector3.up*(j*.208f),new(.054f,.036f,.054f),Orange);
                m.Box(grip+new Vector3(-s*.135f,j*.27f,0),new(.31f,.066f,.063f),Steel);
            }
            m.Box(new(s*1.125f,1.154f,grip.z),new(.071f,.56f,.079f),Graphite);
            rails[i]=m.Bake(vehicle,exterior,"Telescoping handrail").transform;
            Mechanism(i,s,0,0,0);
        }
    }

    static void Bridge(CabinMesh m)
    {
        m.Box(new(0,.94f,1.4f),new(2.24f,.12f,3.0f),Graphite);
        m.Box(new(0,2.92f,.91f),new(2.2f,.14f,2.02f),Rubber);
        m.Box(new(0,2.81f,2.356f),new(1.895f,.056f,1.02f),Rubber,16);
        m.Box(new(0,1.28f,2.767f),new(1.91f,.60f,.09f),Graphite);
        for(int j=0;j<12;j++) m.Box(new(0,1.005f,j*.229f),new(1.94f,.013f,.212f),Rubber);
        foreach(int s in new[]{-1,1})
        {
            float x=s*1.054f;
            m.Box(new(x,1.91f,.315f),new(.10f,1.87f,.83f),Graphite);
            m.Box(new(x,1.473f,1.05f),new(.10f,.97f,.79f),Graphite);
            m.Box(new(x,1.95f,1.055f),new(.158f,.093f,.75f),Rubber);
            m.Box(new(x,2.21f,.724f),new(.13f,1.14f,.106f),Steel);
            m.Box(new(x,1.235f,2.02f),new(.12f,.542f,1.28f),Graphite);
            m.Box(new(s*.981f,1.238f,1.98f),new(.04f,.255f,.87f),Rubber);
            for(int k=0;k<8;k++)
                m.Box(new(s*.951f,1.25f,1.69f+k*.08f),new(.032f,.194f,.029f),Steel,15);
            m.Box(new(x,2.773f,1.34f),new(.14f,.22f,1.39f),Steel);
            m.Bar(new(s*1.049f,2.735f,1.89f),new(s*.86f,2.507f,2.72f),.125f,Graphite);
            m.Box(new(s*1.072f,2.117f,1.424f),new(.11f,1.47f,.092f),Graphite);
            m.Box(new(s*1.012f,2.06f,1.424f),new(.015f,.51f,.026f),Cyan);
            m.Box(new(s*1.02f,1.493f,2.02f),new(.18f,.074f,1.28f),Rubber);
            m.Box(new(s*1.02f,1.482f,1.966f),new(.19f,.016f,.832f),Orange);
            m.Bar(new(s*.99f,1.59f,2.84f),new(s*.87f,2.76f,2.64f),.105f,Graphite);
            m.Bar(new(s*.93f,1.6f,2.83f),new(s*.81f,2.74f,2.63f),.024f,Steel);
            m.Bar(new(s*.902f,1.65f,2.802f),new(s*.795f,2.66f,2.635f),.012f,Cyan);
            // Bonded glass seal, brushed jamb, removable inspection collars.
            m.Bar(new(s*.886f,1.61f,2.82f),new(s*.777f,2.68f,2.635f),.026f,Rubber);
            m.Bar(new(s*.89f,1.61f,2.792f),new(s*.78f,2.68f,2.609f),.01f,Steel);
            for(int k=0;k<3;k++)
            {
                float t=.13f+.34f*k;
                Vector3 p=Vector3.Lerp(new(s*.955f,1.61f,2.81f),new(s*.842f,2.68f,2.622f),t);
                m.Box(p,new(.115f,.071f,.182f),Titanium,-10,0,s*6);
                m.Box(p+new Vector3(0,0,-.097f),new(.091f,.031f,.014f),Graphite,-10,0,s*6);
                m.Bolt(p.x,p.y,p.z-.106f,.008f);
            }
            m.Bar(new(s*.89f,2.62f,2.63f),new(s*.58f,2.69f,2.6f),.065f,Graphite);
            m.Box(new(s*.91f,2.72f,1.16f),new(.13f,.14f,1.69f),Graphite,0,0,s*35);
            m.Box(new(s*.79f,2.785f,1.17f),new(.048f,.023f,1.64f),White);
            m.Box(new(s*.58f,1.019f,.88f),new(.027f,.012f,1.93f),Orange);
            m.Box(new(s*.71f,1.905f,-.05f),new(.48f,1.81f,.098f),Steel);
            m.Box(new(s*.48f,1.89f,-.05f),new(.05f,1.74f,.122f),Amber);
            m.Box(new(s*.99f,1.86f,.37f),new(.081f,.79f,.51f),Steel);
            for(int k=0;k<9;k++) m.Box(new(s*.935f,1.68f+k*.052f,.37f),new(.04f,.027f,.394f),Rubber);
            m.Text("EVA",new(s*.92f,2.19f,.37f),.085f,White,0,90*s);
        }
        m.Box(new(0,2.665f,2.68f),new(1.88f,.069f,.275f),Graphite,12);
        m.Box(new(0,2.65f,2.54f),new(1.76f,.042f,.044f),Rubber);
        m.Box(new(0,2.64f,2.516f),new(.83f,.012f,.012f),Cyan);
        m.Box(new(0,2.715f,2.135f),new(.84f,.136f,.396f),Steel,15);
        m.Box(new(0,2.63f,2.145f),new(.76f,.078f,.265f),Graphite);
        for(int j=-4;j<=4;j++)
        {
            m.Box(new(j*.076f,2.58f,2.066f),new(.05f,.044f,.073f),Rubber);
            m.Box(new(j*.076f,2.58f,2.025f),new(.032f,.018f,.015f),j%3==0?Amber:Cyan);
        }
        m.Box(new(0,2.77f,-.044f),new(1.96f,.16f,.105f),Graphite);
        m.Text("02 / LAB    03 / CARGO",new(0,2.762f,.014f),.066f,White,0,180);
        // Suspended pilot seat with lateral bolsters and a recessed floor track.
        m.Box(new(0,1.17f,1.31f),new(.45f,.32f,.50f),Steel);
        m.Box(new(0,1.37f,1.40f),new(.67f,.16f,.6f),Rubber);
        m.Box(new(0,1.78f,1.066f),new(.65f,.91f,.14f),Graphite,-8);
        m.Box(new(0,2.13f,1.028f),new(.44f,.31f,.18f),Rubber);
        m.Text("07",new(0,2.136f,.929f),.108f,Hull,0,180);
        for(int i=-1;i<=1;i+=2)
        {
            m.Box(new(i*.315f,1.68f,1.108f),new(.07f,.78f,.16f),Orange,-8);
            m.Box(new(i*.372f,1.506f,1.398f),new(.1f,.096f,.54f),Graphite);
            m.Box(new(i*.372f,1.56f,1.486f),new(.055f,.016f,.23f),Steel);
        }
    }

    void Mechanism(int i, float side, float unlock, float open, float deploy)
    {
        Transform leaf=doors[i];
        latches[i].localRotation=Quaternion.Euler(-36*unlock,0,0);
        leaf.localRotation=Quaternion.Euler(0,-side*92*open,0);
        Vector3 pin=leaf.localPosition+leaf.localRotation*new Vector3(-side*.042f,.478f,-.568f);
        Vector3 axis=pin-struts[i].localPosition;
        struts[i].localRotation=Quaternion.LookRotation(axis);
        struts[i].localScale=new Vector3(1,1,axis.magnitude);
        steps[i].gameObject.SetActive(deploy>0);
        rails[i].gameObject.SetActive(deploy>0);
        steps[i].localPosition=new Vector3(-side*1.17f*(1-deploy),0,.57f);
        rails[i].localPosition=new Vector3(-side*.39f*(1-deploy),-1.12f*(1-deploy),0);
    }

    public void Hatch(float side, float unlock, float open, float deploy, float supply)
    {
        Mechanism(side<0 ? 0 : 1,side,unlock,open,deploy);
        bool active=unlock>0 || supply>=1;
        if(aboard!=active)
        {
            aboard=active;
            key.enabled=fill.enabled=active;
            lighting.SetAboard(active);
        }
        SetPower(supply);
    }

    public void SetWindshieldVisible(bool visible) => windshield.gameObject.SetActive(visible);
    public void SetPassageVisible(bool visible) => aft.SetActive(visible);

    void SetPower(float value)
    {
        if (power==value) return;
        power=value;
        coating.SetFloat(Power,value);
        lit.SetFloat(Power,value);
        // Match the exterior camera's daylight exposure and the scaled vehicle.
        float scale=vehicle.lossyScale.x;
        float intensity=scale*scale*value;
        key.intensity=45000*intensity;
        fill.intensity=29000*intensity;
    }

    public void Tick(float speed, float heat, float steer)
    {
        coating.SetMatrix("_HullInverse", vehicle.worldToLocalMatrix);
        instruments.Tick(speed,vehicle.eulerAngles.y,heat,power,steer);
    }
}
