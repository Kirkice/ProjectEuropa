// Tractor-local envelope shared by the rigid corridor and articulated exterior.
bool InsidePassage(float3 eye)
{
    return abs(eye.x)<.7 && eye.y>1 && eye.y<2.55 && eye.z<1.6 && eye.z> -12.55;
}
