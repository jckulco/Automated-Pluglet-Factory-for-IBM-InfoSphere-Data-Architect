---
name: ida-pluglet-generator
description: >
  Full reference and generation workflow for creating IBM InfoSphere Data
  Architect (IDA) v9.2 pluglets from natural language descriptions. Covers
  the pluglet Java API, pluglets.xml structure, IDA model APIs, common
  patterns, and the step-by-step generation process. Activate this skill
  when in IDA Pluglet Generator mode or whenever generating IDA pluglet code.
---

# IDA Pluglet Generator Skill

## Quick reference

### Required Java structure

Every pluglet **must**:
1. Extend `com.ibm.xtools.pluglets.Pluglet`
2. Implement `com.ibm.datatools.pluglets.ui.DataPluglet`
3. Implement `getName()` returning a unique menu label
4. Implement `getTaskGroups()` returning one or more `DataPlugletTaskGroup` values
5. Implement `isValidSelection(ISelection)` returning true only for supported objects
6. Contain a `plugletmain(String[] args)` entry point

### Environment (never ask the user about these)

| | Path |
|---|---|
| IDA home | `C:\IBM\IDA9.2.0` |
| Plugin JARs | `C:\IBM\SDPShared\plugins` |
| javac | `C:\IBM\IDA9.2.0\jdk\bin\javac.exe` |
| java | `C:\IBM\IDA9.2.0\jdk\jre\bin\java.exe` |
| Java version | IBM J9 JRE 1.8 (Java 8) |

### DataPlugletTaskGroup enum values

| Constant | Menu |
|---|---|
| `CUSTOM_TASKS` | Custom Tasks |
| `MODEL_TASKS` | Model Tasks |
| `DIAGRAM_TASKS` | Diagram Tasks |
| `MODEL_NAVIGATION_TASKS` | Model Navigation Tasks |
| `REPORTING_TASKS` | Reporting Tasks |
| `DEPLOYMENT_TASKS` | Deployment Tasks |

### Inherited members from `Pluglet`

| Member | Description |
|---|---|
| `out` | `PrintStream` — writes to IDA output view |
| `inform(String)` | Modal info dialog |
| `confirm(String)` | Yes/No dialog — returns boolean |
| `input(String)` | Text input dialog — returns String |

---

## Key IDA model classes

### Relational (physical) model — `org.eclipse.datatools.modelbase.sql.*`

```
schema.SQLObject      — base of all SQL objects
schema.Database       — database
schema.Schema         — schema (container of tables/views/indexes)
tables.Table          — base table (check !(obj instanceof ViewTable))
tables.ViewTable      — view
tables.Column         — column
constraints.Index     — index
constraints.ForeignKey
constraints.UniqueConstraint
datatypes.DataType
```

### Logical model — `com.ibm.db.models.logical.*`

```
Entity                — logical entity
Attribute             — entity attribute
LogicalModel          — root
```

### IDA project nodes — `com.ibm.datatools.project.ui.node.*`

```
IModel                — any model root
IPhysicalDataModel    — PDM node
ILogicalDataModel     — LDM node
```

### Pluglet helper tasks — `com.ibm.datatools.pluglets.tasks.*`

```java
PlugletTasks.getInstance().saveModel(model);
PlugletTasks.getInstance().refreshModel(model);
ModelTasks.getInstance();   // model navigation helpers
ResourceTasks.getInstance(); // file I/O helpers
```

---

## Generation workflow

### Step 1 — Gather requirements

Ask (only what is not already stated in the description):
- **What should the pluglet do?**
- **Target selection** — what object must be selected in the DPE? (Table, Schema, PDM, Entity, etc.)
- **Task group** — which Run Pluglet submenu? (default: Custom Tasks)
- **Class name** — derive from description if not given (e.g. `UppercaseTableNamesPluglet`)
- **Output** — output view, CSV file, dialog, in-place model modification?

### Step 2 — Generate `generated/<ClassName>/src/<ClassName>.java`

Use `templates/SimpleDataPluglet.java.tpl` as base. Replace all `{{PLACEHOLDER}}` tokens:

| Token | Value |
|---|---|
| `{{PACKAGE_DECLARATION}}` | Empty (pluglets have no package) or `package <pkg>;` |
| `{{CLASS_NAME}}` | The Java class name |
| `{{PLUGLET_DESCRIPTION}}` | One-line Javadoc summary |
| `{{PLUGLET_MENU_NAME}}` | Display name in the Run Pluglet menu |
| `{{VALID_TARGETS}}` | English description of valid selections |
| `{{TASK_GROUP_ENUM}}` | e.g. `CUSTOM_TASKS` |
| `{{SELECTION_VALIDATION}}` | Java code block inside the `for` loop |
| `{{PLUGLET_BODY}}` | Full implementation inside `plugletmain` |

**Rules:**
- Java 8 only — no var, no streams that require Java 9+.
- Always null-check model objects.
- Always print start/end messages via `out.println()`.
- Never use `System.exit()`.
- Import only what is actually used.

### Step 3 — Generate `generated/<ClassName>/pluglets.xml`

Use `templates/pluglets.xml.tpl`. Include only imports needed by the generated code.
Remove the `{{EXTRA_IMPORTS}}` line if no extras needed.

**CRITICAL: pluglets.xml must have NO XML comments at all.**
The IDA parser rejects the file if it contains `<!--` anywhere, including `--` inside comments.
Write only `<import>` elements inside `<require>`.

**Minimum always required:**
```xml
<?xml version="1.0" encoding="UTF-8"?>
<pluglets>
   <require>
      <import plugin="com.ibm.xtools.pluglets"/>
      <import plugin="com.ibm.datatools.pluglets.ui"/>
      <import plugin="com.ibm.datatools.pluglets.tasks"/>
      <import plugin="com.ibm.datatools.core"/>
      <import plugin="com.ibm.datatools.core.ui"/>
      <import plugin="com.ibm.datatools.project.ui"/>
      <import plugin="org.eclipse.datatools.modelbase.sql"/>
   </require>
</pluglets>
```

**Add for logical model:** `com.ibm.datatools.logical`, `com.ibm.db.models.logical`

**Add for diagram tasks:** `com.ibm.datatools.diagram.core`, `com.ibm.datatools.diagram.er`, `com.ibm.datatools.diagram.er.ui`

**Add for EMF traversal:** `org.eclipse.emf.ecore`, `org.eclipse.datatools.connectivity.sqm.core`

### Step 4 — After writing files, always output

```
Files generated:
  generated/<ClassName>/src/<ClassName>.java
  generated/<ClassName>/pluglets.xml

Build:
  .\scripts\build-pluglet.ps1 -PlugletName "<ClassName>"

Deploy to IDA workspace:
  .\scripts\deploy-pluglet.ps1 -PlugletName "<ClassName>" -IDAWorkspace "<path\to\ida\workspace>"

In IDA after deploy:
  Data Perspective > right-click model object > Run Pluglet > Register Pluglets... > OK
  The pluglet will appear under: Run Pluglet > <TaskGroup> > <PlugletMenuName>
```

---

## Common code patterns

### Iterate all tables in a selected schema

```java
import org.eclipse.emf.common.util.EList;
...
if (obj instanceof Schema) {
    Schema schema = (Schema) obj;
    EList tables = schema.getTables();
    for (int i = 0; i < tables.size(); i++) {
        Object t = tables.get(i);
        if (t instanceof Table && !(t instanceof ViewTable)) {
            Table table = (Table) t;
            // process table
        }
    }
}
```

### Iterate columns in a table

```java
EList columns = table.getColumns();
for (int i = 0; i < columns.size(); i++) {
    Column col = (Column) columns.get(i);
    // process column
}
```

### Rename an object

```java
String oldName = table.getName();
table.setName(newName);
out.println("Renamed: " + oldName + " -> " + newName);
```

### Save the model after changes

```java
// Get the database/model root from any SQL object
Database db = schema.getDatabase();
PlugletTasks.getInstance().saveModel(db);
```

### Show a confirmation before destructive action

```java
if (!confirm("This will rename " + count + " tables. Continue?")) {
    out.println("Cancelled by user.");
    return;
}
```

### Ask user for a string value

```java
String targetSchema = input("Enter the target schema name:");
if (targetSchema == null || targetSchema.trim().isEmpty()) {
    inform("No schema name provided. Aborting.");
    return;
}
```

### Write a CSV report

```java
String outputPath = System.getProperty("user.home") + "\\pluglet_report.csv";
java.io.PrintWriter writer = new java.io.PrintWriter(
    new java.io.FileWriter(outputPath, false));
writer.println("Name,Type,Schema");
// ... write rows ...
writer.close();
out.println("Report saved to: " + outputPath);
```

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Pluglet not in menu after Register | Missing `getName()` / `getTaskGroups()` | Implement both |
| Menu item always greyed out | `isValidSelection()` always false | Fix type check |
| Compile error in IDA | Missing `<import plugin="..."/>` in pluglets.xml | Add the missing import |
| NPE at runtime | Model object null or not loaded | Add null checks |
| Changes lost on reopen | `saveModel()` not called | Add save after edits |

## Limitations (from IBM reference doc)

- Pluglets do NOT work on UML diagrams — only IE-notation (ER) diagrams.
- `CalculateTableColumnLengthPluglet` has a known compile error when importing as sample.
- `SetDefaultValues` only works on physical models and throws NPE for User Defined Type columns.
- `SelectObjectsByName` only selects immediate children of the DPE selection.
