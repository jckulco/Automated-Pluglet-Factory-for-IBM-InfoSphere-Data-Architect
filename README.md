# IDA Pluglets — IBM Bob AI Generator

An **automated pluglet factory** for IBM InfoSphere Data Architect (IDA) 9.2, powered by
IBM Bob (AI coding assistant). Describe what you want a pluglet to do in plain language
and Bob generates the complete, compilable Java source, `pluglets.xml`, build scripts,
and deployment instructions — ready to register in IDA.

---

## What is an IDA pluglet?

A **pluglet** is a plain Java source file that IDA compiles and runs in-process. It can
read and modify any object in an open Physical or Logical Data Model, show SWT dialogs,
write to the IDA output view, and save changes back to the model file. Pluglets appear
in IDA's **Run Pluglet** context menu.

This project gives you:
- A **custom Bob mode** (`IDA Pluglet Generator`) pre-loaded with the full IDA API reference.
- **Reusable templates** for the Java source and `pluglets.xml`.
- **PowerShell scripts** that compile and deploy pluglets into IDA's workspace.
- **Two production-quality pluglets** generated and verified end-to-end.

---

## Prerequisites

| Requirement | Path / Version |
|-------------|---------------|
| IBM InfoSphere Data Architect 9.2 | `C:\IBM\IDA9.2.0` |
| IDA Shared Resources (plugin JARs) | `C:\IBM\SDPShared\plugins` |
| IBM Installation Manager | `C:\IBM\Installation Manager` |
| IBM J9 JRE 1.8 (bundled with IDA) | `C:\IBM\IDA9.2.0\jdk` |
| IBM Bob (AI coding assistant) | installed alongside IDA |
| PowerShell 5.1+ | included with Windows 10/11 |

IDA's **Pluglet Support** feature must be enabled. If it is not, re-run IBM Installation
Manager → Modify → select the Pluglet Support checkbox.

---

## Repository layout

```
IDA_Pluglets_Bob/
├── README.md                                    ← this file
├── docs/
│   ├── pluglet-generation-guide.md              ← full IDA API reference (also loaded as Bob skill)
│   └── known-issues.md                          ← all pitfalls discovered during development
├── templates/
│   ├── SimpleDataPluglet.java.tpl               ← Java pluglet template with {{PLACEHOLDER}} tokens
│   └── pluglets.xml.tpl                         ← pluglets.xml template (no XML comments)
├── scripts/
│   ├── build-pluglet.ps1                        ← compile with IDA's javac against all required JARs
│   └── deploy-pluglet.ps1                       ← inject pluglet into existing Eclipse project
├── generated/
│   ├── HelloWorldPluglet/                       ← sample / proof-of-concept pluglet
│   │   ├── src/HelloWorldPluglet.java
│   │   ├── bin/HelloWorldPluglet.class
│   │   ├── pluglets.xml
│   │   └── README.md
│   └── JdbcImportPluglet/                       ← production JDBC → Physical Data Model importer
│       ├── src/JdbcImportPluglet.java
│       ├── bin/ (22 .class files)
│       ├── pluglets.xml
│       └── README.md
├── InfoSphere Data Architect Pluglets.pdf       ← IBM official pluglet reference document
└── .bob/
    ├── custom_modes.yaml                        ← IDA Pluglet Generator mode definition
    └── skills/
        └── ida-pluglet-generator.md             ← skill loaded by the mode
```

---

## Quick start — generate a new pluglet with Bob

1. Open this folder in **IBM Bob**.
2. Select the **IDA Pluglet Generator** mode from the mode picker.
3. Describe your pluglet in plain language, for example:

   > *"Create a pluglet that renames all tables in the selected schema to uppercase"*

4. Bob will ask for the target object type and task group if not clear, then generate:
   - `generated/<ClassName>/src/<ClassName>.java` — complete implementation
   - `generated/<ClassName>/pluglets.xml` — plugin dependency list

5. Compile and deploy:

```powershell
.\scripts\build-pluglet.ps1  -PlugletName "MyPluglet"
.\scripts\deploy-pluglet.ps1 -PlugletName "MyPluglet"
```

6. In IDA: right-click a model → **Run Pluglet → Register Pluglets…** → **OK** → run it.

---

## Included pluglets

### HelloWorldPluglet — proof of concept

| | |
|--|--|
| **Task group** | Custom Tasks |
| **Valid on** | Any SQL object |
| **What it does** | Prints name and type of every selected object to the output view |
| **Purpose** | Validate the full generate → compile → deploy → register pipeline |

→ See [`generated/HelloWorldPluglet/README.md`](generated/HelloWorldPluglet/README.md)

---

### JdbcImportPluglet — JDBC → Physical Data Model importer

| | |
|--|--|
| **Task group** | Model Tasks |
| **Valid on** | Physical Data Model node |
| **What it does** | Connects to any JDBC database and imports selected tables as a `.dbm` file |
| **Supports** | PostgreSQL, MySQL, Oracle, SQL Server, DB2, SQLite, any JDBC driver |

Features:
- SWT connection dialog with JAR browser and **Test Connection** button
- Tree browser for catalogs → schemas → tables → columns
- Checkbox multi-select with Select All / Deselect All
- Imports columns with correct SQL data types, PKs, FKs, and indexes
- Writes native IDA XMI format (`<!--xtools2_universal_type_manager-->` header)

→ See [`generated/JdbcImportPluglet/README.md`](generated/JdbcImportPluglet/README.md)

---

## Build script reference

### `build-pluglet.ps1`

Compiles a pluglet source file against the full IDA classpath.

```powershell
.\scripts\build-pluglet.ps1 -PlugletName "JdbcImportPluglet"
.\scripts\build-pluglet.ps1 -PlugletName "JdbcImportPluglet" -VerboseOutput
```

The classpath includes all 25 required plugin JARs from `C:\IBM\SDPShared\plugins`,
including the correct Windows x64 SWT JAR.

### `deploy-pluglet.ps1`

Injects a compiled pluglet into an existing IDA Eclipse project.

```powershell
# Deploy into the default project (Project1)
.\scripts\deploy-pluglet.ps1 -PlugletName "JdbcImportPluglet"

# Deploy into a different project in a custom workspace
.\scripts\deploy-pluglet.ps1 -PlugletName "JdbcImportPluglet" `
    -IDAWorkspace "C:\Users\me\IBM\rationalsdp\workspace" `
    -TargetProject "MyDataProject"
```

Adds `PlugletsNature` and `JavaNature` to the project's `.project` file if missing,
and writes the correct `.classpath` with the `requiredPlugins` container.

---

## Critical rules for pluglet development

> These were all learned the hard way. See [`docs/known-issues.md`](docs/known-issues.md) for full details.

1. **Never put XML comments in `pluglets.xml`.** IDA's parser rejects the entire file
   silently if `<!--` appears anywhere. No imports resolve. Zero error messages.

2. **Always re-register after deploying.** IDA caches classloaders per-registration,
   not per-run. Updated `.class` files are not picked up until you re-register.

3. **Deploy into an existing Eclipse project.** IDA only discovers projects that are
   in Eclipse's internal metadata tree. Creating a new directory in the workspace
   folder is not enough.

4. **The DTP SQL model uses cross-references, not containment** for
   `Database→Schema` and `Schema→Table`. When writing EMF objects, every
   `Schema`, `Table`, and `Index` must be added to `resource.getContents()` directly.
   Or — even simpler — write the XMI string directly as the `JdbcImportPluglet` does.

5. **`Schema.Catalog` is `lowerBound="1"` (mandatory).** The diagram renderer
   dereferences `getCatalog()` unconditionally. Always emit a `<SQLSchema:Catalog>`
   element and link every schema to it.

---

## Pluglet anatomy

```java
import com.ibm.xtools.pluglets.Pluglet;           // base class
import com.ibm.datatools.pluglets.ui.DataPluglet; // IDA interface
import com.ibm.datatools.pluglets.ui.DataPlugletTaskGroup;

public class MyPluglet extends Pluglet implements DataPluglet {

    private static final DataPlugletTaskGroup[] taskGroups =
        new DataPlugletTaskGroup[] { DataPlugletTaskGroup.CUSTOM_TASKS };

    @Override public String getName()                    { return "My Pluglet"; }
    @Override public DataPlugletTaskGroup[] getTaskGroups() { return taskGroups; }

    @Override
    public boolean isValidSelection(ISelection selection) {
        // return true when this pluglet should be enabled
    }

    public void plugletmain(String[] args) {
        out.println("Running...");   // PrintWriter — writes to IDA output view
        inform("Done!");             // modal info dialog
    }
}
```

**Available task groups:**
`CUSTOM_TASKS` · `MODEL_TASKS` · `DIAGRAM_TASKS` · `MODEL_NAVIGATION_TASKS` · `REPORTING_TASKS` · `DEPLOYMENT_TASKS`

---

## Known issues

See [`docs/known-issues.md`](docs/known-issues.md) for all 11 issues documented during development, including:

- XML comment parsing bug in IDA's `pluglets.xml` parser
- EMF cross-reference vs containment model structure
- Mandatory `Schema.Catalog` reference causing diagram NPEs
- Trial license restriction on Overview Diagram authoring
- Build classpath missing SWT / EMF XMI JARs

---

## References

- IBM InfoSphere Data Architect Pluglets PDF — included in this repository (`InfoSphere Data Architect Pluglets.pdf`)
- DTP SQL Model ecore: `org.eclipse.datatools.modelbase.sql` (source inspected from `C:\IBM\SDPShared\plugins`)
- Eclipse 4.8 / Photon API: https://help.eclipse.org/photon/
