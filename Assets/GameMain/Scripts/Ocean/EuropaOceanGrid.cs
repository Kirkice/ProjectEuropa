using UnityEngine;
using UnityEngine.Rendering;

internal static class EuropaOceanGrid
{
    // Swells fade out by 230 m. Keep the last displaced cells inside the regular grid
    // even when the mesh origin is snapped a few cells away from the camera.
    const float WaveDiameter = 480f;

    static (int segments, int levels, float cell) Layout(int resolution, float size)
    {
        // Each 2:1 join must land on a corner. Limit the whole mesh to 16-bit indices.
        int segments = Mathf.Clamp(resolution, 8, 120) & ~3;
        float cell = Mathf.Min(size, WaveDiameter) / segments;
        int levels = 0;
        while (cell > 0.3f)
        {
            cell *= 0.5f;
            levels++;
        }
        return (segments, levels, cell);
    }

    internal static float Cell(int resolution, float size) => Layout(resolution, size).cell;

    internal static Mesh Build(int resolution, float size)
    {
        var (segments, levels, cell) = Layout(resolution, size);
        int half = segments / 2;
        int square = (segments + 1) * (segments + 1);
        int hole = (half + 1) * (half + 1);
        bool horizon = size > WaveDiameter;
        int perimeter = 4 * (horizon ? segments + 2 : segments);
        int vertexCount = square + levels * (square - hole) + (horizon ? perimeter : 0);
        // A triangulated disk has two triangles per non-boundary vertex, plus B - 2.
        int indexCount = 3 * (2 * vertexCount - perimeter - 2);
        var data = Mesh.AllocateWritableMeshData(1);
        var buffers = data[0];
        buffers.SetVertexBufferParams(vertexCount, new VertexAttributeDescriptor(VertexAttribute.Position));
        buffers.SetIndexBufferParams(indexCount, IndexFormat.UInt16);
        var vertices = buffers.GetVertexData<Vector3>();
        var indices = buffers.GetIndexData<ushort>();
        vertices[0] = Vector3.zero;
        int vertex = 1, index = 0;
        int previous = 0, previousSide = 0;

        void Triangle(int a, int b, int c)
        {
            indices[index++] = (ushort)a;
            indices[index++] = (ushort)b;
            indices[index++] = (ushort)c;
        }

        // Store each square perimeter clockwise from (-radius, +radius). Reuse the
        // previous perimeter verbatim, including every midpoint at a change of LOD.
        void Ring(int side, float radius, float step)
        {
            int start = vertex;
            for (int i = 0; i < side; i++)
            {
                float along = (i - side / 2) * step;
                vertices[start + i] = new Vector3(along, 0f, radius);
                vertices[start + side + i] = new Vector3(radius, 0f, -along);
                vertices[start + 2 * side + i] = new Vector3(-along, 0f, -radius);
                vertices[start + 3 * side + i] = new Vector3(-radius, 0f, along);
            }
            vertex += 4 * side;

            bool stitch = previousSide > side;
            for (int edge = 0; edge < 4; edge++)
            {
                int inner = previous + edge * previousSide;
                int outer = start + edge * side;
                int before = edge == 0 ? vertex - 1 : outer - 1;
                // Maintain the same XZ diagonal across all four quadrants, so a
                // whole-cell translation doesn't flip the interpolated wave surface.
                bool forward = (edge & 1) == 0;
                // A narrow horizon strip can have concave corner quads. Always
                // connect its inner and outer corners directly.
                if (forward && side <= segments)
                {
                    Triangle(inner, before, outer + 1);
                    Triangle(before, outer, outer + 1);
                }
                else
                {
                    Triangle(inner, before, outer);
                    Triangle(inner, outer, outer + 1);
                }

                for (int i = outer + 1; i < outer + side - 1; i++)
                {
                    int next = inner + (stitch ? 2 : 1);
                    if (next == start) next = previous;
                    if (stitch)
                    {
                        Triangle(inner, i, inner + 1);
                        Triangle(inner + 1, i, i + 1);
                        Triangle(inner + 1, i + 1, next);
                    }
                    else if (forward)
                    {
                        Triangle(inner, i, i + 1);
                        Triangle(inner, i + 1, next);
                    }
                    else
                    {
                        Triangle(inner, i, next);
                        Triangle(next, i, i + 1);
                    }
                    inner = next;
                }
            }
            previous = start;
            previousSide = side;
        }

        for (int level = 0; level <= levels; level++)
        {
            float step = cell * (1 << level);
            int first = level == 0 ? 1 : half / 2 + 1;
            for (int r = first; r <= half; r++)
                Ring(2 * r, r * step, step);
        }
        if (horizon)
            Ring(segments + 2, size * 0.5f, size / (segments + 2));

        var bounds = new Bounds(Vector3.zero, new Vector3(size, 16f, size));
        buffers.subMeshCount = 1;
        buffers.SetSubMesh(0, new SubMeshDescriptor(0, indexCount)
        {
            vertexCount = vertexCount,
            bounds = bounds
        }, MeshUpdateFlags.DontRecalculateBounds);
        var mesh = new Mesh { name = "EuropaOceanMesh", hideFlags = HideFlags.HideAndDontSave };
        Mesh.ApplyAndDisposeWritableMeshData(data, mesh, MeshUpdateFlags.DontRecalculateBounds);
        mesh.bounds = bounds;
        mesh.UploadMeshData(true);
        return mesh;
    }
}
