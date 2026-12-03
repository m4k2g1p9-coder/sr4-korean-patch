using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Text;

// Stream-based v10 packfile reader (handles > 2 GB archives)
public class SrPackS : IDisposable {
    public List<SrEntry> Entries = new List<SrEntry>();
    public long DataOffset; public uint Flags, CompSize; FileStream fs;
    public SrPackS(string path) {
        fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read);
        var h = new byte[40]; fs.Read(h, 0, 40);
        if (BitConverter.ToUInt32(h, 0) != 0x51890ace || BitConverter.ToUInt32(h, 4) != 10) throw new Exception("not v10 packfile");
        Flags = BitConverter.ToUInt32(h, 16); uint count = BitConverter.ToUInt32(h, 20), ts = BitConverter.ToUInt32(h, 24), ns = BitConverter.ToUInt32(h, 28); CompSize = BitConverter.ToUInt32(h, 36);
        var table = new byte[ts]; fs.Read(table, 0, (int)ts); var names = new byte[ns]; fs.Read(names, 0, (int)ns);
        DataOffset = 40 + ts + ns;
        for (int i = 0; i < count; i++) {
            var e = new SrEntry();
            e.NameOff = BitConverter.ToUInt32(table, i * 24); e.Offset = BitConverter.ToUInt32(table, i * 24 + 8); e.Size = BitConverter.ToUInt32(table, i * 24 + 12);
            e.CompSize = BitConverter.ToUInt32(table, i * 24 + 16); e.Flags = BitConverter.ToUInt32(table, i * 24 + 20);
            int end = Array.IndexOf(names, (byte)0, (int)e.NameOff); e.Name = Encoding.UTF8.GetString(names, (int)e.NameOff, end - (int)e.NameOff);
            Entries.Add(e);
        }
    }
    // returns null when the entry cannot be read standalone (solid archive)
    public byte[] Read(SrEntry e) {
        fs.Position = DataOffset + e.Offset;
        if (e.CompSize == 0xffffffff) { var r = new byte[e.Size]; int got = 0; while (got < r.Length) { int n = fs.Read(r, got, r.Length - got); if (n <= 0) throw new Exception("eof"); got += n; } return r; }
        var c = new byte[e.CompSize]; fs.Read(c, 0, c.Length);
        try { var d = SrPack.Inflate(c, 0, c.Length); if (d.Length == e.Size) return d; } catch { }
        return null;
    }
    public void Dispose() { fs.Dispose(); }
}

public class BankStat { public int Dmav, WithSub, Patched, NoRoom, Multi, Single, DroppedSlots; }

// VWSB voice bank: DMAV entries with per-language subtitle blocks. Rewrites subtitles in place (file size unchanged).
public static class SrBank {
    public const int Slots = 14; public const int JP = 3, US = 0;
    public static bool IsBank(byte[] b) { return b.Length > 28 && b[0] == 'V' && b[1] == 'W' && b[2] == 'S' && b[3] == 'B'; }
    // ko: key "MEDIA/GROUP/EVENT/variant" (upper hex) -> already glyph-encoded text. dump: optional listing of original texts
    public static BankStat Patch(byte[] buf, Dictionary<string, string> ko, int slot, List<string> dump) {
        var st = new BankStat();
        int count = BitConverter.ToInt32(buf, 24);
        for (int i = 0; i < count; i++) {
            uint media = BitConverter.ToUInt32(buf, 28 + i * 16); int off = BitConverter.ToInt32(buf, 32 + i * 16), n = BitConverter.ToInt32(buf, 36 + i * 16);
            if (off + 36 > buf.Length || buf[off] != 'D' || buf[off + 1] != 'M' || buf[off + 2] != 'A' || buf[off + 3] != 'V') continue;
            st.Dmav++;
            uint group = BitConverter.ToUInt32(buf, off + 8), key = BitConverter.ToUInt32(buf, off + 12);
            int sub = BitConverter.ToInt32(buf, off + 24), suboff = BitConverter.ToInt32(buf, off + 28);
            if (sub == 0) continue;
            st.WithSub++;
            int t = off + 36 + suboff; int ver = BitConverter.ToInt32(buf, t);
            string idp = media.ToString("X8") + "/" + group.ToString("X8") + "/" + key.ToString("X8") + "/";
            if (ver == 2 || ver == 3) {
                st.Multi++;
                int variants = ver == 3 ? 1 : 2; int np = Slots * variants; int block = t + 4 + np * 8; int area = t + sub - block;
                var strs = new string[np];
                for (int j = 0; j < np; j++) {
                    int size = BitConverter.ToInt32(buf, t + 4 + j * 8), delta = BitConverter.ToInt32(buf, t + 8 + j * 8);
                    if (size == 0) continue;
                    strs[j] = Encoding.Unicode.GetString(buf, block + delta, size - 2);
                }
                if (dump != null) for (int v = 0; v < variants; v++) dump.Add(idp + v + "\tver" + ver + "\tsub=" + sub + "\tarea=" + area + "\tus=" + strs[v * Slots + US] + "\tsl=" + strs[v * Slots + slot]);
                bool any = false;
                for (int v = 0; v < variants; v++) { string k; if (ko.TryGetValue(idp + v, out k)) { strs[v * Slots + slot] = k; any = true; } }
                if (!any) continue;
                // drop other languages (last first) until everything fits
                Func<int> need = () => { int s = 0; foreach (var x in strs) if (x != null) s += (x.Length + 1) * 2; return s; };
                for (int j = np - 1; j >= 0 && need() > area; j--) { int sl = j % Slots; if (sl == slot || sl == US || strs[j] == null) continue; strs[j] = null; st.DroppedSlots++; }
                for (int j = np - 1; j >= 0 && need() > area; j--) { if (j % Slots == slot || strs[j] == null) continue; strs[j] = null; st.DroppedSlots++; }
                if (need() > area) { st.NoRoom++; continue; }
                Array.Clear(buf, t + 4, np * 8 + area); int p = 0;
                for (int j = 0; j < np; j++) {
                    if (strs[j] == null) continue;
                    var raw = Encoding.Unicode.GetBytes(strs[j]); int size = raw.Length + 2;
                    Array.Copy(BitConverter.GetBytes(size), 0, buf, t + 4 + j * 8, 4); Array.Copy(BitConverter.GetBytes(p), 0, buf, t + 8 + j * 8, 4);
                    Array.Copy(raw, 0, buf, block + p, raw.Length); p += size;
                }
                st.Patched++;
            } else {
                st.Single++;
                int area = sub - 16; int size = ver; if (size < 2 || sub - size < 16 || sub - size > 20) continue;
                if (dump != null) dump.Add(idp + "0\tsingle\tsub=" + sub + "\tarea=" + area + "\tus=" + Encoding.Unicode.GetString(buf, t + 16, Math.Max(0, size - 2)));
                string k; if (!ko.TryGetValue(idp + "0", out k)) continue;
                var raw = Encoding.Unicode.GetBytes(k);
                if (raw.Length + 2 > area) { st.NoRoom++; continue; }
                Array.Clear(buf, t + 16, area); Array.Copy(raw, 0, buf, t + 16, raw.Length); Array.Copy(BitConverter.GetBytes(raw.Length + 2), 0, buf, t, 4);
                st.Patched++;
            }
        }
        return st;
    }
}
