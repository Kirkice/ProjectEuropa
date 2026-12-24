using System.Collections.Generic;
using UnityEngine;

internal sealed partial class CabinMesh
{
    public static readonly Color Titanium = new(.17f,.194f,.22f,.5f), Glass = new(.006f,.015f,.022f),
        Recess = new(.003f,.004f,.005f);
    static class Atlas
    {
        internal static readonly Color32[] Finishes = { Hull, Graphite, Steel, Rubber, Orange, Glass, Titanium, Recess };
    }
    readonly List<MeshRenderer> fittings;
    public CabinMesh(List<MeshRenderer> fittings = null) => this.fittings = fittings;

    // Six inset faces, twelve rolled edges and eight corner caps. Smooth normals only
    // across the edge strips so wide panels stay flat under the strip lights.
    void Bevel(Vector3 c, Vector3 size, Color32 paint, Quaternion q)
    {
        Vector3 half = size*.5f;
        float r = Mathf.Min(.019f,.32f*Mathf.Min(half.x,Mathf.Min(half.y,half.z)));
        Vector3 span = half-Vector3.one*r;
        int first = points.Count;
        for(int corner=0;corner<8;corner++)
        {
            Vector3 s = new((corner&1)==0?-1:1,(corner&2)==0?-1:1,(corner&4)==0?-1:1);
            Vector3 p = c+q*Vector3.Scale(span,s);
            for(int axis=0;axis<3;axis++)
            {
                Vector3 n=Vector3.zero;
                n[axis]=s[axis];
                n=q*n;
                points.Add(p+n*r); normals.Add(n); colors.Add(paint);
            }
            int a=first+corner*3;
            Triangle(a,a+1,a+2);
            for(int i=0;i<3;i++)
            {
                if((corner&(1<<i))!=0) continue;
                int j=(i+1)%3,k=(i+2)%3,b=a+(3<<i);
                Quad(a+j,b+j,b+k,a+k);
                if((corner&(1<<j))==0) Quad(a+k,b+k,b+k+(3<<j),a+k+(3<<j));
            }
        }
        // Resolve winding once all forward-referenced corners exist.
        const int indices = (6*2 + 12*2 + 8)*3;
        for(int i=triangles.Count-indices;i<triangles.Count;i+=3)
        {
            int a=triangles[i],b=triangles[i+1],d=triangles[i+2];
            if(Vector3.Dot(Vector3.Cross(points[b]-points[a],points[d]-points[a]),points[a]-c)<0)
            { triangles[i+1]=d; triangles[i+2]=b; }
        }
    }

    void Triangle(int a,int b,int c) { triangles.Add(a);triangles.Add(b);triangles.Add(c); }
    void Quad(int a,int b,int c,int d) { Triangle(a,b,c);Triangle(a,c,d); }

    public void Dial(Vector3 c,float radius,float depth,Color paint,int sides=24)
    {
        int start=points.Count;
        for(int k=0;k<sides;k++)
        {
            float t=2*Mathf.PI*k/sides;
            Vector3 radial=new(Mathf.Cos(t),Mathf.Sin(t),0);
            points.Add(c+radial*radius); normals.Add(radial);
            points.Add(c+radial*radius-Vector3.forward*(depth*.8f)); normals.Add(radial);
            points.Add(c+radial*(radius*.87f)-Vector3.forward*depth); normals.Add(Vector3.back);
            colors.Add(paint); colors.Add(paint); colors.Add(paint);
            int a=start+3*k,b=start+3*((k+1)%sides);
            Quad(a,a+1,b+1,b); Quad(a+1,a+2,b+2,b+1);
            if(k>0 && k<sides-1) Triangle(start+2,b+2,a+2);
        }
    }

    public void Bolt(float x,float y,float z,float r=.006f)
    {
        Dial(new(x,y,z),r*1.28f,.0015f,Rubber,12);
        Dial(new(x,y,z-.0014f),r,.0025f,Steel,12);
        Dial(new(x,y,z-.004f),r*.47f,.0005f,Rubber,6);
    }

    // The eight HDRP atlas tiles use the same order in albedo, mask and normal.
    void MapSurface(Mesh mesh)
    {
        var uv = new Vector2[points.Count];
        int tile=0;
        var finishes=Atlas.Finishes;
        for(int i=0;i<uv.Length;i++)
        {
            Color32 p=colors[i];
            if(p.a==0) continue;
            if(!finishes[tile].Equals(p))
            {
                tile=System.Array.IndexOf(finishes,p);
                if(tile<0) throw new System.ArgumentException($"Unmapped flight deck finish {p}");
            }
            Vector3 pos=points[i],n=normals[i];
            float u=Mathf.Abs(n.x)>.7f?pos.z:pos.x;
            float v=Mathf.Abs(n.y)>.7f?pos.z:pos.y;
            uv[i]=new Vector2(((tile%4)+.5f+.45f*Mathf.Sin(u*1.47f))*.25f,
                              (1-(tile/4)+.5f+.45f*Mathf.Sin((v-1.35f)*1.65f))*.5f);
        }
        mesh.uv=uv;
        mesh.RecalculateTangents();
    }
}
