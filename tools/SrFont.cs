using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

// Saints Row IV TNFV v4 font (.vf3_pc) + DXT5 texture helpers
public class SrChar { public int Spacing, ByteWidth, Offset; public short Kern, User; }
public class SrFont {
    public byte[] Header; // 0xD0 bytes
    public List<byte[]> Kerning = new List<byte[]>(); // 8 bytes each? stored raw
    public List<SrChar> Chars = new List<SrChar>();
    public List<int> U = new List<int>(), V = new List<int>();
    public byte[] Tail;
    public int KernSize;
    public int NumChars { get { return BitConverter.ToInt32(Header, 8); } }
    public int FirstAscii { get { return BitConverter.ToInt32(Header, 0x0C); } }
    public int Height { get { return BitConverter.ToInt16(Header, 0x14); } }
    public int NumKern { get { return BitConverter.ToInt32(Header, 0x20); } }
    public string PegName { get { return CStr(0x28); } }
    public string BitmapName { get { return CStr(0x68); } }
    string CStr(int off) { int e = Array.IndexOf(Header, (byte)0, off); return Encoding.ASCII.GetString(Header, off, e - off); }
    public SrFont(byte[] d, int kernSize) {
        KernSize = kernSize;
        Header = new byte[0xD0]; Array.Copy(d, Header, 0xD0);
        int p = 0xD0;
        for (int i = 0; i < NumKern; i++) { var k = new byte[kernSize]; Array.Copy(d, p, k, 0, kernSize); Kerning.Add(k); p += kernSize; }
        for (int i = 0; i < NumChars; i++) {
            var c = new SrChar(); c.Spacing = BitConverter.ToInt32(d, p); c.ByteWidth = BitConverter.ToInt32(d, p + 4);
            c.Offset = BitConverter.ToInt32(d, p + 8); c.Kern = BitConverter.ToInt16(d, p + 12); c.User = BitConverter.ToInt16(d, p + 14);
            Chars.Add(c); p += 16;
        }
        for (int i = 0; i < NumChars; i++) { U.Add(BitConverter.ToInt32(d, p)); p += 4; }
        for (int i = 0; i < NumChars; i++) { V.Add(BitConverter.ToInt32(d, p)); p += 4; }
        Tail = new byte[d.Length - p]; Array.Copy(d, p, Tail, 0, Tail.Length);
    }
    public byte[] ToBytes() {
        var ms = new MemoryStream(); var w = new BinaryWriter(ms);
        var h = (byte[])Header.Clone(); Array.Copy(BitConverter.GetBytes(Chars.Count), 0, h, 8, 4);
        w.Write(h);
        foreach (var k in Kerning) w.Write(k);
        foreach (var c in Chars) { w.Write(c.Spacing); w.Write(c.ByteWidth); w.Write(c.Offset); w.Write(c.Kern); w.Write(c.User); }
        foreach (var u in U) w.Write(u);
        foreach (var v in V) w.Write(v);
        w.Write(Tail);
        return ms.ToArray();
    }
    public void SetName(int off, string s) { for (int i = 0; i < 0x40; i++) Header[off + i] = 0; var b = Encoding.ASCII.GetBytes(s); Array.Copy(b, 0, Header, off, b.Length); }
}

public static class Dxt {
    static void C565(int c, out int r, out int g, out int b) { r = ((c >> 11) & 31) * 255 / 31; g = ((c >> 5) & 63) * 255 / 63; b = (c & 31) * 255 / 31; }
    // decode DXT5 (or DXT3 when dxt3=true) level into RGBA byte array (w*h*4)
    public static byte[] Decode(byte[] src, int off, int w, int h, bool dxt3) {
        var o = new byte[w * h * 4]; int p = off;
        for (int by = 0; by < h; by += 4) for (int bx = 0; bx < w; bx += 4) {
            var a = new byte[16];
            if (dxt3) {
                for (int i = 0; i < 16; i++) { int v = (src[p + i / 2] >> ((i & 1) * 4)) & 15; a[i] = (byte)(v * 17); }
            } else {
                int a0 = src[p], a1 = src[p + 1]; ulong bits = 0; for (int i = 0; i < 6; i++) bits |= (ulong)src[p + 2 + i] << (8 * i);
                var pal = new int[8]; pal[0] = a0; pal[1] = a1;
                if (a0 > a1) for (int i = 1; i < 7; i++) pal[i + 1] = ((7 - i) * a0 + i * a1) / 7;
                else { for (int i = 1; i < 5; i++) pal[i + 1] = ((5 - i) * a0 + i * a1) / 5; pal[6] = 0; pal[7] = 255; }
                for (int i = 0; i < 16; i++) a[i] = (byte)pal[(int)((bits >> (3 * i)) & 7)];
            }
            p += 8;
            int c0 = src[p] | src[p + 1] << 8, c1 = src[p + 2] | src[p + 3] << 8; uint idx = BitConverter.ToUInt32(src, p + 4); p += 8;
            var cr = new int[4]; var cg = new int[4]; var cb = new int[4];
            C565(c0, out cr[0], out cg[0], out cb[0]); C565(c1, out cr[1], out cg[1], out cb[1]);
            cr[2] = (2 * cr[0] + cr[1]) / 3; cg[2] = (2 * cg[0] + cg[1]) / 3; cb[2] = (2 * cb[0] + cb[1]) / 3;
            cr[3] = (cr[0] + 2 * cr[1]) / 3; cg[3] = (cg[0] + 2 * cg[1]) / 3; cb[3] = (cb[0] + 2 * cb[1]) / 3;
            for (int i = 0; i < 16; i++) {
                int x = bx + (i & 3), y = by + (i >> 2); if (x >= w || y >= h) continue;
                int k = (int)((idx >> (2 * i)) & 3), q = (y * w + x) * 4;
                o[q] = (byte)cr[k]; o[q + 1] = (byte)cg[k]; o[q + 2] = (byte)cb[k]; o[q + 3] = a[i];
            }
        }
        return o;
    }
    static int To565(int r, int g, int b) { return ((r * 31 + 127) / 255) << 11 | ((g * 63 + 127) / 255) << 5 | ((b * 31 + 127) / 255); }
    // encode one 4x4 block (DXT5) from RGBA
    public static void EncodeBlock(byte[] rgba, int w, int bx, int by, byte[] dst, int p) {
        int amin = 255, amax = 0; int rmin = 255, gmin = 255, bmin = 255, rmax = 0, gmax = 0, bmax = 0;
        for (int i = 0; i < 16; i++) {
            int q = ((by + (i >> 2)) * w + bx + (i & 3)) * 4;
            int a = rgba[q + 3]; amin = Math.Min(amin, a); amax = Math.Max(amax, a);
            rmin = Math.Min(rmin, rgba[q]); rmax = Math.Max(rmax, rgba[q]); gmin = Math.Min(gmin, rgba[q + 1]); gmax = Math.Max(gmax, rgba[q + 1]); bmin = Math.Min(bmin, rgba[q + 2]); bmax = Math.Max(bmax, rgba[q + 2]);
        }
        // alpha: 8-value mode with a0=max > a1=min
        dst[p] = (byte)amax; dst[p + 1] = (byte)amin; ulong bits = 0;
        for (int i = 0; i < 16; i++) {
            int q = ((by + (i >> 2)) * w + bx + (i & 3)) * 4; int a = rgba[q + 3]; int code;
            if (amax == amin) code = 0;
            else {
                int t = (int)Math.Round((double)(amax - a) * 7 / (amax - amin)); // 0 => amax, 7 => amin
                code = t == 0 ? 0 : t == 7 ? 1 : t + 1;
            }
            bits |= (ulong)code << (3 * i);
        }
        for (int i = 0; i < 6; i++) dst[p + 2 + i] = (byte)(bits >> (8 * i));
        int c0 = To565(rmax, gmax, bmax), c1 = To565(rmin, gmin, bmin);
        if (c0 < c1) { int t = c0; c0 = c1; c1 = t; }
        int r0, g0, b0, r1, g1, b1; C565(c0, out r0, out g0, out b0); C565(c1, out r1, out g1, out b1);
        var pr = new int[] { r0, r1, (2 * r0 + r1) / 3, (r0 + 2 * r1) / 3 }; var pg = new int[] { g0, g1, (2 * g0 + g1) / 3, (g0 + 2 * g1) / 3 }; var pb = new int[] { b0, b1, (2 * b0 + b1) / 3, (b0 + 2 * b1) / 3 };
        uint idx = 0;
        if (c0 != c1) for (int i = 0; i < 16; i++) {
            int q = ((by + (i >> 2)) * w + bx + (i & 3)) * 4; int best = 0, bd = int.MaxValue;
            for (int k = 0; k < 4; k++) { int dr = rgba[q] - pr[k], dg = rgba[q + 1] - pg[k], db = rgba[q + 2] - pb[k]; int d = dr * dr + dg * dg + db * db; if (d < bd) { bd = d; best = k; } }
            idx |= (uint)best << (2 * i);
        }
        p += 8; dst[p] = (byte)c0; dst[p + 1] = (byte)(c0 >> 8); dst[p + 2] = (byte)c1; dst[p + 3] = (byte)(c1 >> 8);
        Array.Copy(BitConverter.GetBytes(idx), 0, dst, p + 4, 4);
    }
    public static byte[] Downsample(byte[] rgba, int w, int h) {
        int nw = Math.Max(1, w / 2), nh = Math.Max(1, h / 2); var o = new byte[nw * nh * 4];
        for (int y = 0; y < nh; y++) for (int x = 0; x < nw; x++) for (int c = 0; c < 4; c++) {
            int s = 0; for (int dy = 0; dy < 2; dy++) for (int dx = 0; dx < 2; dx++) s += rgba[((Math.Min(h - 1, 2 * y + dy)) * w + Math.Min(w - 1, 2 * x + dx)) * 4 + c];
            o[(y * nw + x) * 4 + c] = (byte)((s + 2) / 4);
        }
        return o;
    }
}
