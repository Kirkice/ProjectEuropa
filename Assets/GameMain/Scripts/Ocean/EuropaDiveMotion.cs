using UnityEngine;

internal static class EuropaDiveMotion
{
    // Sweep all the way to the requested position, including at boost speed. Keep
    // a small skin so a second sweep can slide along the first contact plane.
    public static Vector3 Move(Vector3 start, Vector3 delta, float radius)
    {
        const float skin = 0.015f;
        for (int pass = 0; pass < 3; ++pass)
        {
            float distance = delta.magnitude;
            if (distance < 0.00001f) break;
            Vector3 dir = delta / distance;
            if (!Physics.SphereCast(start, radius, dir, out var hit, distance + skin,
                1 << EuropaSeaTerrain.CollisionLayer, QueryTriggerInteraction.Ignore))
                return start + delta;
            float travel = Mathf.Max(hit.distance - skin, 0f);
            start += dir * travel;
            delta = Vector3.ProjectOnPlane(dir * (distance - travel), hit.normal);
        }
        return start;
    }
}
