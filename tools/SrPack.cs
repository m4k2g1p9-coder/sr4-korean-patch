using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Text;

// Reader/writer for Saints Row IV little-endian v10 packfiles (.vpp_pc / .str2_pc)
public class SrEntry {
    public string Name; public uint Offset, Size, CompSize, Flags, NameOff, ExtOff;
}
public class SrPack {
    public uint Magic, Version, Unk, Length, Flags, Count, TableSize, NamesSize, RawSize, CompSize;
    public List<SrEntry> Entries = new List<SrEntry>();
    public long DataOffset; byte[] all; byte[] solid;
    public SrPack(byte[] data) {
        all = data;
        var br = new BinaryReader(new MemoryStream(data));
        Magic = br.ReadUInt32(); Version = br.ReadUInt32(); Unk = br.ReadUInt32(); Length = br.ReadUInt32();
        Flags = br.ReadUInt32(); Count = br.ReadUInt32(); TableSize = br.ReadUInt32(); NamesSize = br.ReadUInt32();
        RawSize = br.ReadUInt32(); CompSize = br.ReadUInt32();
        if (Magic != 0x51890ace || Version != 10) throw new Exception("not v10 packfile");
        var table = br.ReadBytes((int)TableSize); var names = br.ReadBytes((int)NamesSize);
        DataOffset = 40 + TableSize + NamesSize;
        for (int i = 0; i < Count; i++) {
            var e = new SrEntry();
            e.NameOff = BitConverter.ToUInt32(table, i * 24); e.ExtOff = BitConverter.ToUInt32(table, i * 24 + 4);
            e.Offset = BitConverter.ToUInt32(table, i * 24 + 8); e.Size = BitConverter.ToUInt32(table, i * 24 + 12);
            e.CompSize = BitConverter.ToUInt32(table, i * 24 + 16); e.Flags = BitConverter.ToUInt32(table, i * 24 + 20);
            int end = Array.IndexOf(names, (byte)0, (int)e.NameOff);
            e.Name = Encoding.UTF8.GetString(names, (int)e.NameOff, end - (int)e.NameOff);
            Entries.Add(e);
        }
    }
    public static SrPack Open(string path) { return new SrPack(File.ReadAllBytes(path)); }
    public static byte[] Inflate(byte[] src, int off, int len) {
        using (var ms = new MemoryStream(src, off + 2, len - 2))
        using (var ds = new DeflateStream(ms, CompressionMode.Decompress))
        using (var o = new MemoryStream()) { ds.CopyTo(o); return o.ToArray(); }
    }
    public byte[] Read(SrEntry e) {
        if (e.CompSize == 0xffffffff) { var r = new byte[e.Size]; Array.Copy(all, DataOffset + e.Offset, r, 0, e.Size); return r; }
        byte[] d = null;
        try { d = Inflate(all, (int)(DataOffset + e.Offset), (int)e.CompSize); } catch { d = null; }
        if (d != null && d.Length == e.Size) return d;
        if (solid == null) solid = Inflate(all, (int)DataOffset, (int)CompSize);
        long raw = 0; foreach (var x in Entries) { if (x == e) break; raw += x.Size; }
        var res = new byte[e.Size]; Array.Copy(solid, raw, res, 0, e.Size); return res;
    }
    public SrEntry Find(string name) { foreach (var e in Entries) if (string.Equals(e.Name, name, StringComparison.OrdinalIgnoreCase)) return e; return null; }
}
