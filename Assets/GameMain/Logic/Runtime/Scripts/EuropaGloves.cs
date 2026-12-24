using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;
using static CabinMesh;

// One mirrored pair of close-up gloves. The full body uses the lower-detail suit rig.
internal sealed class EuropaGloves
{
    readonly Transform left, right;
    readonly Mesh mesh;
    readonly Material fabric;
    readonly float scale;

    public EuropaGloves(Transform camera, Shader shader, float suitScale)
    {
        scale = suitScale * .55f;
        mesh = Glove();
        fabric = new Material(shader) { name = "EVA / gauntlets" };
        fabric.SetFloat("_Exterior", 1);
        left = Hand(camera, -1);
        right = Hand(camera, 1);
    }

    Transform Hand(Transform parent, int side)
    {
        var go = new GameObject(side < 0 ? "EVA / port glove" : "EVA / starboard glove");
        go.transform.SetParent(parent,false);
        go.transform.localScale = new Vector3(side,1,1)*scale;
        go.AddComponent<MeshFilter>().sharedMesh = mesh;
        var r = go.AddComponent<MeshRenderer>();
        r.sharedMaterial = fabric;
        r.shadowCastingMode = ShadowCastingMode.Off;
        return go.transform;
    }

    public void Pose(float aspect, float stride, float gait, float tuck)
    {
        bool visible = tuck < 1;
        if (left.gameObject.activeSelf != visible)
        {
            left.gameObject.SetActive(visible);
            right.gameObject.SetActive(visible);
        }
        if (!visible) return;
        float breath = Mathf.Sin(Time.time*1.86f);
        float swing = Mathf.Sin(stride*2*Mathf.PI/1.88f)*gait;
        float width = Mathf.Clamp(aspect*.15f,.145f,.34f);
        Place(left,-1,width,breath,-swing,tuck);
        Place(right,1,width,breath,swing,tuck);
    }

    void Place(Transform hand,int side,float width,float breath,float swing,float tuck)
    {
        hand.localPosition = new Vector3(side*(width-.022f*swing),-.243f+.006f*breath+.022f*swing-.24f*tuck,.362f+.034f*swing)*scale;
        hand.localRotation = Quaternion.Euler(3-5*swing+2*breath,side*(-26+4*swing),side*(24+6*swing));
    }

    public void Dispose()
    {
        if (left) Object.Destroy(left.gameObject);
        if (right) Object.Destroy(right.gameObject);
        Object.Destroy(mesh);
        Object.Destroy(fabric);
    }

    static Mesh Glove()
    {
        var points = new List<Vector3>();
        var triangles = new List<int>();
        var colors = new List<Color32>();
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
        Band(-.24f,.025f,.069f,Hull);
        Band(-.068f,.02f,.071f,Graphite);
        Band(-.052f,-.021f,.074f,Orange);
        Band(-.024f,-.009f,.073f,Steel);
        Band(-.009f,.026f,.061f,Rubber);
        Pad(new(0,0,.003f),new(.003f,0,.132f),.065f,.036f,Graphite);
        Pad(new(0,.015f,.016f),new(0,.022f,.107f),.061f,.024f,Hull);
        Pad(new(0,.039f,.036f),new(0,.042f,.069f),.038f,.005f,Steel);
        Pad(new(0,.044f,.048f),new(0,.045f,.057f),.026f,.003f,Orange);
        for (int i=0;i<4;i++)
        {
            float x=(i-1.5f)*.029f, end=.16f-.006f*(i-1)*(i-1);
            Vector3 knuckle=new(x,.012f,.084f), joint=new(x*1.12f,.002f,end);
            Pad(knuckle,joint,.016f,.019f,Graphite);
            Pad(knuckle+Vector3.up*.013f,joint+new Vector3(0,.013f,-.01f),.014f,.012f,Hull);
            Pad(joint-new Vector3(0,0,.014f),new(x*1.13f,-.032f,end+.034f),.015f,.015f,Steel);
            Pad(new(x*1.13f,-.019f,end+.023f),new(x,-.064f,end+.032f),.014f,.016f,Rubber);
        }
        Pad(new(-.028f,0,.036f),new(-.089f,-.012f,.096f),.025f,.024f,Hull);
        Pad(new(-.077f,-.011f,.078f),new(-.098f,-.024f,.137f),.021f,.021f,Graphite);
        Pad(new(-.092f,-.018f,.115f),new(-.091f,-.04f,.157f),.018f,.02f,Rubber);
        var mesh = new Mesh { name="EVA pressure glove" };
        mesh.SetVertices(points);
        mesh.SetColors(colors);
        mesh.SetTriangles(triangles,0);
        mesh.RecalculateNormals();
        mesh.UploadMeshData(true);
        return mesh;
    }
}
