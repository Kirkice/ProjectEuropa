using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;

// Cabin fittings are batched by moving assembly, not by paint or individual switch.
internal sealed partial class CabinMesh
{
    public static readonly Color Hull = new(.62f,.69f,.72f), Graphite = new(.046f,.074f,.102f),
        Steel = new(.26f,.345f,.41f,.5f), Rubber = new(.012f,.019f,.027f), Orange = new(.92f,.155f,.018f),
        Cyan = new(.075f,.86f,1,0), Amber = new(1,.32f,.035f,0), White = new(.83f,.96f,1,0);
    readonly List<Vector3> points = new(), normals = new();
    readonly List<Color32> colors = new();
    readonly List<int> triangles = new();

    public void Box(Vector3 center, Vector3 size, Color color, float pitch=0, float yaw=0, float roll=0) =>
        Block(center, size, color, Quaternion.Euler(pitch,yaw,roll));

    public void Bar(Vector3 a, Vector3 b, float width, Color color)
    {
        Vector3 axis = b-a;
        Block((a+b)*.5f, new Vector3(width,width,axis.magnitude), color, Quaternion.FromToRotation(Vector3.forward,axis));
    }

    void Block(Vector3 c, Vector3 size, Color32 paint, Quaternion q)
    {
        if (fittings != null && paint.a != 0 && Mathf.Min(size.x,Mathf.Min(size.y,size.z)) >= .004f)
        {
            Bevel(c,size,paint,q);
            return;
        }
        Vector3 x=q*Vector3.right, y=q*Vector3.up, z=q*Vector3.forward;
        Vector3 a=x*(size.x*.5f), b=y*(size.y*.5f), d=z*(size.z*.5f);
        Face(c+a,b,d,x,paint); Face(c-a,d,b,-x,paint);
        Face(c+b,d,a,y,paint); Face(c-b,a,d,-y,paint);
        Face(c+d,a,b,z,paint); Face(c-d,b,a,-z,paint);
    }

    void Face(Vector3 c, Vector3 a, Vector3 b, Vector3 normal, Color32 paint)
    {
        int n=points.Count;
        points.Add(c-a-b); points.Add(c+a-b); points.Add(c+a+b); points.Add(c-a+b);
        for (int i=0;i<4;i++) { normals.Add(normal); colors.Add(paint); }
        triangles.Add(n); triangles.Add(n+1); triangles.Add(n+2);
        triangles.Add(n); triangles.Add(n+2); triangles.Add(n+3);
    }

    const string Alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/-.:+";
    // Five columns, least-significant bit at the top.
    static readonly byte[] Glyphs = {
        126,9,9,9,126, 127,73,73,73,54, 62,65,65,65,34, 127,65,65,34,28, 127,73,73,73,65,
        127,9,9,9,1, 62,65,73,73,122, 127,8,8,8,127, 65,65,127,65,65, 32,64,65,63,1,
        127,8,20,34,65, 127,64,64,64,64, 127,2,12,2,127, 127,4,8,16,127, 62,65,65,65,62,
        127,9,9,9,6, 62,65,81,33,94, 127,9,25,41,70, 70,73,73,73,49, 1,1,127,1,1,
        63,64,64,64,63, 31,32,64,32,31, 63,64,56,64,63, 99,20,8,20,99, 7,8,112,8,7, 97,81,73,69,67,
        62,81,73,69,62, 0,66,127,64,0, 98,81,73,73,70, 34,65,73,73,54, 24,20,18,127,16,
        39,69,69,69,57, 62,73,73,73,50, 1,113,9,5,3, 54,73,73,73,54, 38,73,73,73,62,
        32,16,8,4,2, 8,8,8,8,8, 0,0,96,0,0, 0,0,54,0,0, 8,8,62,8,8
    };

    public void Text(string text, Vector3 center, float height, Color color, float pitch=0, float yaw=0)
    {
        Quaternion q=Quaternion.Euler(pitch,yaw,0);
        float pixel=height/7;
        Vector3 x=q*Vector3.right*pixel, y=q*Vector3.up*pixel;
        for(int i=0;i<text.Length;i++)
        {
            int glyph=Alphabet.IndexOf(text[i]);
            if(glyph<0) continue;
            for(int j=0;j<5;j++)
            {
                int bits=Glyphs[glyph*5+j];
                for(int row=0;row<7;row++)
                {
                    if((bits & (1<<row))==0) continue;
                    int first=row;
                    while(row<6 && (bits & (2<<row))!=0) row++;
                    Vector3 c=center+x*(6*i+j-3*text.Length+1)+y*(3-(first+row)*.5f);
                    Face(c,y*((row-first+1)*.5f),x*.5f,q*Vector3.back,color);
                }
            }
        }
    }

    public GameObject Bake(Transform parent, Material material, string name)
    {
        var obj=new GameObject(name,typeof(MeshFilter),typeof(MeshRenderer));
        obj.transform.SetParent(parent,false);
        var mesh=new Mesh {name=name};
        if(points.Count>65535) mesh.indexFormat=IndexFormat.UInt32;
        mesh.SetVertices(points); mesh.SetNormals(normals); mesh.SetColors(colors);
        var renderer=obj.GetComponent<MeshRenderer>();
        renderer.sharedMaterial=material;
        if (fittings != null)
        {
            var lamps = new List<int>();
            int solid = 0;
            for (int t=0;t<triangles.Count;t+=3)
            {
                if (colors[triangles[t]].a==0)
                {
                    lamps.Add(triangles[t]); lamps.Add(triangles[t+1]); lamps.Add(triangles[t+2]);
                }
                else
                    for (int k=0;k<3;k++) triangles[solid++]=triangles[t+k];
            }
            if (lamps.Count!=0)
            {
                mesh.subMeshCount=2;
                mesh.SetTriangles(lamps,1);
                renderer.sharedMaterials=new[]{material,material};
            }
            mesh.SetTriangles(triangles,0,solid,0);
            MapSurface(mesh);
            fittings.Add(renderer);
        }
        else mesh.SetTriangles(triangles,0);
        mesh.UploadMeshData(true);
        obj.GetComponent<MeshFilter>().sharedMesh=mesh;
        renderer.shadowCastingMode=ShadowCastingMode.Off;
        renderer.receiveShadows=false;
        points.Clear(); normals.Clear(); colors.Clear(); triangles.Clear();
        return obj;
    }
}
