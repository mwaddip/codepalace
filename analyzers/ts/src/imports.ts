// analyzers/ts/src/imports.ts
import { Project } from "ts-morph";

export type ImportSpec =
  | { kind: "local"; specifier: string; names: string[] }
  | { kind: "external"; specifier: string; names: string[] };

export interface FileImports {
  file: string;
  imports: ImportSpec[];
  exports: string[];
}

/** Parse imports and top-level export names from a set of TS files. */
export function parseImports(files: string[]): FileImports[] {
  const project = new Project({
    compilerOptions: { allowJs: true, skipLibCheck: true },
    useInMemoryFileSystem: false,
  });
  const results: FileImports[] = [];
  for (const f of files) {
    project.addSourceFileAtPath(f);
  }
  for (const f of files) {
    const sf = project.getSourceFileOrThrow(f);
    const imports: ImportSpec[] = [];
    for (const imp of sf.getImportDeclarations()) {
      const spec = imp.getModuleSpecifierValue();
      const isLocal = spec.startsWith(".") || spec.startsWith("/");
      const names: string[] = [];
      const defaultImport = imp.getDefaultImport();
      if (defaultImport) names.push("default");
      const namespaceImport = imp.getNamespaceImport();
      if (namespaceImport) names.push("*");
      for (const named of imp.getNamedImports()) {
        names.push(named.getName());
      }
      imports.push({
        kind: isLocal ? "local" : "external",
        specifier: spec,
        names,
      });
    }
    const exports = Array.from(sf.getExportedDeclarations().keys());
    results.push({ file: f, imports, exports });
  }
  return results;
}
