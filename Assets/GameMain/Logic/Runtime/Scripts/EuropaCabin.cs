using UnityEngine;
using static CabinMesh;

internal sealed class EuropaCabin
{
    public static readonly Vector3 Eye = new(0, 2.06f, 1.45f);
    readonly Transform vehicle, inside;
    readonly Material coating, exterior;
    readonly Transform[] liners = new Transform[2], steps = new Transform[2];
    readonly EuropaInstruments instruments;
    readonly MeshRenderer shell;
    readonly EuropaConvoy convoy;
    float power = -1;
    static readonly int Power = Shader.PropertyToID("_CabinPower");
    static readonly int Aperture = Shader.PropertyToID("_Aperture");

    public EuropaCabin(Transform rover, EuropaConvoy train, Shader shader)
    {
        vehicle = rover;
        convoy = train;
        shell = rover.GetComponent<MeshRenderer>();
        coating = new Material(shader) { name = "EU-07 / flight deck" };
        exterior = new Material(shader) { name = "EU-07 / airlocks" };
        exterior.SetFloat(Power, .56f);
        exterior.SetFloat("_Exterior", 1);
        exterior.SetFloat(Aperture, 0);
        inside = new GameObject("EU-07 / pressurized volume").transform;
        inside.SetParent(rover, false);
        inside.gameObject.SetActive(false);
        var mesh = new CabinMesh();
        BuildEntry(mesh);
        Bridge(mesh);
        mesh.Bake(inside, coating, "Bridge");
        EuropaAft.Build(mesh);
        mesh.Bake(inside, coating, "Lab and cargo");
        instruments = new EuropaInstruments(inside, coating);
    }

    public void Dispose()
    {
        var meshes = new System.Collections.Generic.HashSet<Mesh>();
        foreach (var filter in vehicle.GetComponentsInChildren<MeshFilter>(true))
        {
            var mat = filter.GetComponent<MeshRenderer>().sharedMaterial;
            if ((mat == coating || mat == exterior) && meshes.Add(filter.sharedMesh)) Object.Destroy(filter.sharedMesh);
        }
        Object.Destroy(coating);
        Object.Destroy(exterior);
    }

    void BuildEntry(CabinMesh m)
    {
        for (int i=0; i<2; i++)
        {
            int s = i*2-1;
            // Inner trim behind the factory side window. The exterior door is part of the rover mesh.
            m.Box(new(s*1.05f,1.36f,1.42f),new(.112f,.74f,1.01f),Steel);
            m.Box(new(s*.985f,1.62f,1.42f),new(.065f,.14f,1.02f),Rubber);
            m.Box(new(s*.947f,1.61f,1.4f),new(.019f,.017f,.61f),Amber);
            m.Box(new(s*.963f,1.43f,1.38f),new(.095f,.068f,.36f),Graphite);
            liners[i] = m.Bake(inside,coating,"Inner sill").transform;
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
            steps[i].localPosition = Vector3.forward*.57f;
            steps[i].gameObject.SetActive(false);
        }
    }

    static void Bridge(CabinMesh m)
    {
        m.Box(new(0,.94f,1.4f),new(2.24f,.12f,3.0f),Graphite);
        m.Box(new(0,2.92f,1.4f),new(2.24f,.14f,3.0f),Rubber);
        m.Box(new(0,1.28f,2.85f),new(2.23f,.60f,.16f),Graphite);
        for(int j=0;j<12;j++) m.Box(new(0,1.005f,j*.229f),new(1.94f,.013f,.212f),Rubber);
        foreach(int s in new[]{-1,1})
        {
            float x=s*1.054f;
            m.Box(new(x,1.91f,.315f),new(.10f,1.87f,.83f),Graphite);
            m.Box(new(x,1.36f,2.38f),new(.12f,.74f,1.0f),Steel);
            m.Box(new(x,2.74f,1.76f),new(.14f,.23f,2.14f),Steel);
            m.Box(new(s*.98f,2.14f,1.91f),new(.11f,1.05f,.11f),Graphite);
            m.Box(new(s*.918f,2.13f,1.91f),new(.015f,.51f,.026f),Cyan);
            m.Box(new(s*.99f,1.66f,2.38f),new(.18f,.14f,.98f),Rubber);
            m.Bar(new(s*.99f,1.59f,2.84f),new(s*.87f,2.76f,2.64f),.156f,Graphite);
            m.Bar(new(s*.89f,1.6f,2.83f),new(s*.77f,2.74f,2.63f),.033f,Steel);
            m.Bar(new(s*.856f,1.65f,2.802f),new(s*.76f,2.6f,2.635f),.016f,Cyan);
            m.Bar(new(s*.89f,2.65f,2.63f),new(s*.52f,2.82f,2.6f),.16f,Graphite);
            m.Box(new(s*.91f,2.72f,1.46f),new(.13f,.14f,2.29f),Graphite,0,0,s*35);
            m.Box(new(s*.79f,2.785f,1.37f),new(.048f,.023f,2.04f),White);
            m.Box(new(s*.58f,1.019f,.88f),new(.027f,.012f,1.93f),Orange);
            m.Box(new(s*.71f,1.905f,-.05f),new(.48f,1.81f,.098f),Steel);
            m.Box(new(s*.48f,1.89f,-.05f),new(.05f,1.74f,.122f),Amber);
            m.Box(new(s*.99f,1.86f,.37f),new(.081f,.79f,.51f),Steel);
            for(int k=0;k<9;k++) m.Box(new(s*.935f,1.68f+k*.052f,.37f),new(.04f,.027f,.394f),Rubber);
            m.Text("EVA",new(s*.92f,2.19f,.37f),.085f,White,0,90*s);
        }
        m.Box(new(0,2.76f,2.72f),new(2.08f,.23f,.37f),Graphite,8);
        m.Box(new(0,2.625f,2.57f),new(1.76f,.058f,.094f),Rubber);
        m.Box(new(0,2.61f,2.516f),new(.83f,.014f,.012f),Cyan);
        m.Box(new(0,2.746f,2.27f),new(.84f,.192f,.54f),Steel);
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

    public void Hatch(float side, float open, float supply, bool aboard)
    {
        int i = side < 0 ? 0 : 1;
        float unlock = Mathf.SmoothStep(0,1,open*4);
        liners[i].localPosition = Vector3.down*(.82f*open);
        steps[i].gameObject.SetActive(open>.03f);
        steps[i].localScale = new Vector3(Mathf.Max(.01f,unlock),1,1);
        steps[i].localPosition = new Vector3(side*1.15f*(1-unlock),0,.57f);
        shell.enabled = !aboard;
        inside.gameObject.SetActive(aboard || open>0);
        convoy.Hatch(aboard ? 0 : side*open);
        coating.SetFloat(Aperture, aboard ? 0 : side);
        SetPower(supply);
    }

    void SetPower(float value)
    {
        if (power==value) return;
        power=value;
        coating.SetFloat(Power,value);
    }

    public void Tick(float speed, float heat, float steer)
    {
        coating.SetMatrix("_HullInverse", vehicle.worldToLocalMatrix);
        instruments.Tick(speed,vehicle.eulerAngles.y,heat,power,steer);
    }
}
