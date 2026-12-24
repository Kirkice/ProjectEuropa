using UnityEngine;
using UnityEngine.Rendering;

internal sealed class EuropaHelmet
{
    readonly Transform shell;
    readonly Mesh mesh;
    readonly Material material;
    readonly float scale;
    static readonly int Sun = Shader.PropertyToID("_SunDirection");
    static readonly int Wake = Shader.PropertyToID("_Wake");
    bool waking;

    public EuropaHelmet(Transform parent,Shader shader,Texture2D visor,Texture2D sealDetail,float scale)
    {
        this.scale=scale;
        var go=new GameObject("EVA / pressure dome",typeof(MeshFilter),typeof(MeshRenderer));
        shell=go.transform;
        shell.SetParent(parent,false);
        mesh=Dome();
        go.GetComponent<MeshFilter>().sharedMesh=mesh;
        material=new Material(shader) { name="EVA / laminated shield",mainTexture=visor };
        material.SetTexture("_SealDetail",sealDetail);
        var renderer=go.GetComponent<MeshRenderer>();
        renderer.sharedMaterial=material;
        renderer.shadowCastingMode=ShadowCastingMode.Off;
        renderer.motionVectorGenerationMode=MotionVectorGenerationMode.ForceNoMotion;
    }

    // Cross section in suit metres. The clear centre needs no draw at all.
    static Mesh Dome()
    {
        const int sides=192;
        float[] radius={.54f,.66f,.75f,.82f,.88f,.93f,.96f,.982f,.991f,1,1.012f,1.023f,1.04f,1.07f,1.16f,1.4f};
        float[] depth={.222f,.214f,.206f,.198f,.19f,.183f,.178f,.175f,.173f,.172f,.169f,.168f,.165f,.159f,.13f,.054f};
        var vertices=new Vector3[sides*radius.Length];
        var uv=new Vector2[vertices.Length];
        var indices=new int[sides*(radius.Length-1)*6];
        int t=0;
        for(int k=0;k<sides;k++)
        {
            float angle=k*2*Mathf.PI/sides;
            Vector2 radial=new(Mathf.Cos(angle),Mathf.Sin(angle));
            for(int j=0;j<radius.Length;j++)
            {
                int a=j*sides+k,b=j*sides+(k+1)%sides;
                vertices[a]=new Vector3(radial.x*.218f*radius[j],radial.y*.218f*radius[j],depth[j]);
                uv[a]=radial*radius[j];
                if(j==0) continue;
                indices[t++]=a-sides; indices[t++]=b-sides; indices[t++]=a;
                indices[t++]=b-sides; indices[t++]=b; indices[t++]=a;
            }
        }
        var m=new Mesh { name="EVA / dome and neck seal", vertices=vertices,uv=uv,triangles=indices };
        m.UploadMeshData(true);
        return m;
    }

    public void WakeUp(float time, float breath, float purge, float closed)
    {
        waking = true;
        material.SetVector(Wake, new Vector4(breath, purge, closed, time));
    }

    public void Clear()
    {
        if (!waking) return;
        waking = false;
        material.SetVector(Wake, Vector4.zero);
    }

    public void Pose(Camera view,Vector3 sun,float headYaw,float pitch,float seal)
    {
        if(shell.gameObject.activeSelf!=(seal>0)) shell.gameObject.SetActive(seal>0);
        if(seal<=0) return;
        // The eye leads the suit; the ring remains attached to the pressure collar.
        Quaternion q=view.transform.rotation*Quaternion.Euler(-Mathf.Clamp(pitch*.09f,-4,5)*seal,-headYaw*.21f*seal,0);
        Vector3 offset=new(-headYaw*.00038f,Mathf.Clamp(pitch*.0002f,-.008f,.011f),-.115f*(1-seal));
        shell.SetPositionAndRotation(view.transform.position+q*(offset*scale),q);
        // Widen the aperture, not the eye relief. Uniform scaling leaves the apparent FOV unchanged.
        float width = 1.11f * Mathf.Max(1,view.aspect*9/16);
        shell.localScale = new Vector3(width,width,1) * scale;
        material.SetVector(Sun,sun);
    }

    public void Dispose()
    {
        Object.Destroy(material);
        Object.Destroy(mesh);
        if(shell) Object.Destroy(shell.gameObject);
    }
}
