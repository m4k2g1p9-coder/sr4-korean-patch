using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;
using System.Text;

// ---------- .le_strings (version 1, 64-bit offsets) ----------
public class LeStrings {
    public ushort BucketCount;
    public List<List<uint>> Buckets = new List<List<uint>>();          // keys per bucket, in offset-array order
    public Dictionary<uint, string> Text = new Dictionary<uint, string>();
    public List<uint> StringOrder = new List<uint>();                  // keys in on-disk string order
    public LeStrings(byte[] d) {
        if (BitConverter.ToUInt32(d, 0) != 0xa84c7f73 || BitConverter.ToUInt16(d, 4) != 1) throw new Exception("bad le_strings");
        BucketCount = BitConverter.ToUInt16(d, 6);
        uint total = BitConverter.ToUInt32(d, 8);
        var offs = new List<long>(); var keyAt = new Dictionary<long, uint>();
        var perBucketOffs = new List<List<long>>();
        for (int b = 0; b < BucketCount; b++) {
            long size = (long)BitConverter.ToUInt64(d, 12 + b * 16), start = (long)BitConverter.ToUInt64(d, 20 + b * 16);
            var l = new List<long>();
            for (int i = 0; i < size; i++) { long o = (long)BitConverter.ToUInt64(d, (int)(start + i * 8)); l.Add(o); offs.Add(o); }
            perBucketOffs.Add(l);
        }
        if (offs.Count != total) throw new Exception("count mismatch");
        var sorted = new List<long>(offs); sorted.Sort();
        for (int i = 0; i < sorted.Count; i++) {
            long o = sorted[i]; long end = i + 1 < sorted.Count ? sorted[i + 1] : d.Length;
            uint key = BitConverter.ToUInt32(d, (int)o);
            int len = (int)(end - o - 4); // includes terminator + any padding
            string s = Encoding.Unicode.GetString(d, (int)o + 4, len);
            int z = s.IndexOf('\0'); if (z >= 0) s = s.Substring(0, z);
            Text[key] = s; keyAt[o] = key; StringOrder.Add(key);
        }
        foreach (var l in perBucketOffs) { var k = new List<uint>(); foreach (var o in l) k.Add(keyAt[o]); Buckets.Add(k); }
    }
    public byte[] ToBytes() {
        var ms = new MemoryStream(); var w = new BinaryWriter(ms);
        int total = Text.Count;
        w.Write(0xa84c7f73u); w.Write((ushort)1); w.Write(BucketCount); w.Write((uint)total);
        long tableStart = 12 + BucketCount * 16;
        long arrays = tableStart; var bucketStart = new long[BucketCount];
        for (int b = 0; b < BucketCount; b++) { bucketStart[b] = arrays; arrays += Buckets[b].Count * 8; }
        // string positions
        var pos = new Dictionary<uint, long>(); long p = arrays;
        foreach (var k in StringOrder) { pos[k] = p; p += 4 + (Text[k].Length + 1) * 2; }
        for (int b = 0; b < BucketCount; b++) { w.Write((ulong)Buckets[b].Count); w.Write(Buckets[b].Count == 0 ? ulong.MaxValue : (ulong)bucketStart[b]); }
        for (int b = 0; b < BucketCount; b++) foreach (var k in Buckets[b]) w.Write((ulong)pos[k]);
        foreach (var k in StringOrder) { w.Write(k); w.Write(Encoding.Unicode.GetBytes(Text[k])); w.Write((ushort)0); }
        return ms.ToArray();
    }
}

// ---------- charlist mapping ----------
public class CharMap {
    public Dictionary<int, int> ToSlot = new Dictionary<int, int>();   // unicode -> glyph code
    public Dictionary<int, int> ToUni = new Dictionary<int, int>();    // glyph code -> unicode
    public int NextSlot = 0x100;
    public CharMap(string charlist) {
        foreach (var line in charlist.Split('\n')) {
            var s = line.Trim(); int cp; if (s.Length == 0 || !int.TryParse(s, out cp)) continue;
            if (cp <= 0x100) { ToSlot[cp] = cp; ToUni[cp] = cp; }
            else { ToSlot[cp] = NextSlot; ToUni[NextSlot] = cp; NextSlot++; }
        }
    }
    public string Decode(string s) { var sb = new StringBuilder(); foreach (char c in s) { int u; sb.Append(ToUni.TryGetValue(c, out u) ? (char)u : c); } return sb.ToString(); }
    // returns null if a char is not available
    public string Encode(string s, List<int> missing) {
        var sb = new StringBuilder();
        foreach (char c in s) {
            int g;
            if (c < 0x20 && (c == '\n' || c == '\r' || c == '\t')) { sb.Append(c); continue; }
            if (ToSlot.TryGetValue(c, out g)) sb.Append((char)g);
            else if (c < 0x100) sb.Append(c);
            else { if (missing != null && !missing.Contains(c)) missing.Add(c); sb.Append('?'); }
        }
        return sb.ToString();
    }
}

// ---------- font extension ----------
public static class FontExt {
    // DXT5 mip level offsets for w x h
    public static List<int[]> Levels(int w, int h, int totalBytes) {
        var l = new List<int[]>(); int off = 0;
        while (off < totalBytes) { int sz = Math.Max(1, (w + 3) / 4) * Math.Max(1, (h + 3) / 4) * 16; l.Add(new int[] { off, w, h }); off += sz; w = Math.Max(1, w / 2); h = Math.Max(1, h / 2); }
        if (off != totalBytes) throw new Exception("mip size mismatch " + off + " vs " + totalBytes);
        return l;
    }
    public static float HangulDx = 0;
    // ink bounds (px, not supersampled) of a codepoint rendered at emPx with no offset: x, y, w, h
    public static float[] Bounds(int cp, string fontName, float emPx) {
        using (var ff = new FontFamily(fontName)) using (var path = new GraphicsPath()) {
            path.AddString(char.ConvertFromUtf32(cp), ff, (int)FontStyle.Bold, emPx, new Point(0, 0), StringFormat.GenericTypographic);
            var b = path.GetBounds(); return new float[] { b.X, b.Y, b.Width, b.Height };
        }
    }
    // Render glyph for codepoint into 26x32-ish cell. returns alpha mask [cellH, width]
    public static byte[,] Render(int cp, string fontName, float emPx, int cellW, int cellH, float baselineY, out int advance) {
        int W = Math.Max(cellW, 48) * 4, H = cellH * 4; // supersample x4
        using (var bmp = new Bitmap(W, H, PixelFormat.Format32bppArgb))
        using (var g = Graphics.FromImage(bmp)) {
            g.Clear(Color.Black); g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = TextRenderingHint.AntiAlias;
            using (var ff = new FontFamily(fontName))
            using (var path = new GraphicsPath()) {
                string s = char.ConvertFromUtf32(cp);
                path.AddString(s, ff, (int)FontStyle.Bold, emPx * 4, new Point(0, 0), StringFormat.GenericTypographic);
                var bb = path.GetBounds();
                // vertical: fixed offset (baselineY = calibrated em-box top, in px); horizontal: hangul uses fixed em-box offset, others centered
                float dy = baselineY * 4;
                float dx;
                if (cp >= 0xAC00 && cp <= 0xD7A3) { advance = cellW; dx = HangulDx * 4; }
                else { advance = Math.Max(4, (int)Math.Ceiling(bb.Width / 4f) + 4); dx = (advance * 4 - bb.Width) / 2f - bb.X; }
                var m = new Matrix(); m.Translate(dx, dy); path.Transform(m);
                g.FillPath(Brushes.White, path);
            }
            var a = new byte[cellH, advance];
            for (int y = 0; y < cellH; y++) for (int x = 0; x < advance; x++) {
                int s = 0; for (int sy = 0; sy < 4; sy++) for (int sx = 0; sx < 4; sx++) s += bmp.GetPixel(x * 4 + sx, y * 4 + sy).R;
                a[y, x] = (byte)Math.Min(255, s / 16);
            }
            return a;
        }
    }
    // Paint glyph masks into level-0 RGBA and re-encode affected blocks at every mip level.
    public static void Apply(byte[] gvbm, int w, int h, List<int[]> rects, List<byte[,]> masks, int dirtyFromY) {
        var lv = Levels(w, h, gvbm.Length);
        var rgba = Dxt.Decode(gvbm, 0, w, h, false);
        for (int i = 0; i < rects.Count; i++) {
            int gx = rects[i][0], gy = rects[i][1]; var m = masks[i];
            for (int y = 0; y < m.GetLength(0); y++) for (int x = 0; x < m.GetLength(1); x++) {
                int q = ((gy + y) * w + gx + x) * 4; rgba[q] = 255; rgba[q + 1] = 255; rgba[q + 2] = 255; rgba[q + 3] = m[y, x];
            }
        }
        byte[] cur = rgba; int cw = w, ch = h;
        for (int L = 0; L < lv.Count; L++) {
            int off = lv[L][0]; int lw = lv[L][1], lh = lv[L][2];
            if (L > 0) { cur = Dxt.Downsample(cur, cw, ch); cw = lw; ch = lh; }
            if (lw < 4 || lh < 4) break;
            int from = (dirtyFromY >> L) / 4 * 4;
            int bpr = lw / 4;
            for (int by = from; by < lh; by += 4) for (int bx = 0; bx < lw; bx += 4) {
                Dxt.EncodeBlock(cur, lw, bx, by, gvbm, off + ((by / 4) * bpr + bx / 4) * 16);
            }
        }
    }
}
