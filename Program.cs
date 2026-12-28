using ICSharpCode.Decompiler;
using ICSharpCode.Decompiler.CSharp;
using ICSharpCode.Decompiler.TypeSystem;

string asm = args[0];
string outDir = args[1];
var decompiler = new CSharpDecompiler(asm, new DecompilerSettings { ThrowOnAssemblyResolveErrors = false });
Directory.CreateDirectory(outDir);
var names = decompiler.TypeSystem.MainModule.TypeDefinitions.Select(t => t.FullName).ToList();
if (args.Length > 2) {
    names = names.Where(n => args.Skip(2).Any(f => n.Contains(f, StringComparison.OrdinalIgnoreCase))).ToList();
}
foreach (var name in names) {
    try {
        var code = decompiler.DecompileTypeAsString(new FullTypeName(name));
        var file = Path.Combine(outDir, name.Replace('<','_').Replace('>','_').Replace('.','_') + ".cs");
        File.WriteAllText(file, code);
        Console.WriteLine(name);
    } catch (Exception e) { Console.Error.WriteLine("ERR " + name + ": " + e.Message); }
}
