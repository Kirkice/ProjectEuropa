#ifndef EUROPA_VISOR_SYMBOLS
#define EUROPA_VISOR_SYMBOLS

// Signed distances in design pixels. Values match HudGraphic.Shape.
#define READOUT_SHADE 0
#define THERMAL 1
#define MOVE 2
#define LOCATOR 3
#define ARROW 4
#define SYSTEM_DIAL 5
#define BEACON_SHADE 6
#define LOOK 7
#define DESCEND 8
#define SKIP 9
#define BOARD 10
#define CAMERA_VIEW 11
#define EXIT_ROVER 12
#define BRAKE 13
#define RESUME 14

float Box(float2 p, float2 halfExtent, float radius)
{
    float2 q = abs(p) - halfExtent + radius;
    return length(max(0, q)) + min(max(q.x, q.y), 0) - radius;
}

float Stroke(float2 p, float2 a, float2 b, float width)
{
    float2 ab = b - a;
    return length(p - a - ab * saturate(dot(p - a, ab) / dot(ab, ab))) - width;
}

float Chevron(float2 p)
{
    return Stroke(float2(p.x, abs(p.y)), float2(-5, 10), float2(5, 0), 2.6);
}

float Rover(float2 p)
{
    // Six-wheel survey rover in profile. Two negative-space windows and roof aerial.
    float hull = Box(p - float2(0, 2), float2(17, 8), 3);
    hull = max(hull, (p.x + p.y * .64 - 17.2) * .84);
    float windows = Box(p - float2(7.6, 4.6), float2(4.4, 2.5), 1);
    windows = min(windows, Box(p - float2(-2, 4.6), float2(3, 2.5), 1));
    hull = max(hull, -windows);
    float mast = Stroke(p, float2(-10, 10), float2(-10, 14), 1.25);
    float wheels = length(float2(min(abs(abs(p.x) - 11.5), abs(p.x)), p.y + 8.3));
    return min(min(max(hull, 6 - wheels), wheels - 4.1), mast);
}

float InstrumentSymbol(float2 p, int kind)
{
    if (kind == THERMAL)
    {
        float tube = Stroke(p, float2(-2, -5), float2(-2, 11), 4);
        float bulb = length(p - float2(-2, -7)) - 7;
        float fluid = Stroke(p, float2(-2, -7), float2(-2, 5), 1.2);
        float marks = Stroke(float2(p.x, abs(p.y - 6)), float2(6, 4), float2(10, 4), 1);
        return min(min(abs(min(tube, bulb)) - 1.45, marks), min(fluid, bulb + 3.9));
    }
    float pulse = Stroke(p, float2(-10, 0), float2(-5, 10), 1.8);
    pulse = min(pulse, Stroke(p, float2(-5, 10), float2(2, -10), 1.8));
    pulse = min(pulse, Stroke(p, float2(2, -10), float2(8, 0), 1.8));
    return min(pulse, Box(float2(abs(p.x) - 13, p.y), float2(5, 1.8), 1.7));
}

float ActionSymbol(float2 p, int kind)
{
    float2 q = abs(p);
    if (kind == MOVE)
    {
        if (q.y > q.x) q = q.yx;
        float head = Stroke(q, float2(11, 5), float2(16, 0), 1.7);
        return min(head, Box(q, float2(15, 1.7), 1.5));
    }
    if (kind == LOOK || kind == RESUME)
    {
        float mouse = abs(Box(p, float2(10, 16), 9)) - 1.6;
        float wheel = Box(p - float2(0, 6), float2(1.6, 4.5), 1.5);
        if (kind == RESUME) return min(mouse, Box(p - float2(-4, 7), float2(3, 5), 2));
        return min(min(mouse, wheel), Chevron(float2(q.x - 16, p.y) * 1.8) / 1.8);
    }
    if (kind == DESCEND)
    {
        float descent = min(Chevron(float2(-p.y, p.x)), Chevron(float2(10 - p.y, p.x)));
        float horizon = abs(length(p - float2(0, -42)) - 33) - 1.8;
        return min(descent, max(horizon, q.y - 15));
    }
    if (kind == SKIP)
    {
        float fwd = max(.6 * p.x + q.y - 4, -12 - p.x);
        return min(fwd, Box(p - float2(12, 0), float2(2, 11), 1.5));
    }
    if (kind == BOARD) return Rover(p);
    if (kind == CAMERA_VIEW)
    {
        float body = Box(p, float2(16, 11), 3.5);
        body = min(body, Box(p - float2(0, 10), float2(8, 5), 2.5));
        return min(max(body, 8.5 - length(p)), length(p) - 4.8);
    }
    if (kind == EXIT_ROVER)
    {
        float door = abs(Box(p + float2(5, 0), float2(10, 13), 2)) - 1.6;
        float arrow = min(Chevron(float2(p.x - 10, p.y) * 1.3) / 1.3, Box(p - float2(4, 0), float2(10, 1.8), 1.5));
        return min(arrow, max(door, min(9 - q.y, p.x)));
    }
    float mark = min(Box(p - float2(0, 2), float2(2, 6), 1.8), length(p + float2(0, 7)) - 2.1);
    if (kind == BRAKE) return min(mark, min(abs(length(p) - 12) - 1.5, max(abs(length(p) - 18) - 1.5, q.y - 10)));
    float warningEdge = max((q.x * .87 + p.y * .5) - 7.6, -p.y - 11);
    return min(mark, abs(warningEdge) - 1.6);
}
#endif
