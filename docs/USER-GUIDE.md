# User guide

ResInsight OPM Windows Integration brings the native Windows Flow simulator and the familiar ResInsight GUI into the same installation. It includes a new model input workspace and retains the standard import, job and visualization workflows.

## Choose a workflow

| What you want to do | Where to start |
| --- | --- |
| Create a new black-oil reservoir model using forms | **Input → Black Oil model** |
| Create a laboratory cylindrical plug experiment | **Input → Coreflood model** |
| Validate or export the model created in the form | **Validate / Preview**, **Flow dry run**, or **Export deck...** |
| Simulate an existing ECLIPSE or OPM input deck on disk | **Scripts/Jobs → Jobs → New OPM Flow Simulation...** |
| Simulate from an existing loaded grid case with a matching input deck | Right-click the grid case and choose **New OPM Flow Simulation...** |
| View existing ECLIPSE or OPM simulation results | **File → Import → Import Grid Models** or **Import Summary Case** |
| Continue working on a saved ResInsight project | **File → Open Project**, select the `.rsp` file |

## Start the application

After building or setting up the project, open `build-integrated/install/Start-ResInsight.cmd`. The bundled native Flow executable and Intel MPI runtime are discovered automatically.

If you have previously used ResInsight with an external solver, check **Edit → Preferences... → OPM Flow**. The native executable is under `bin/opm-flow/bin/flow.exe` inside the installation. Keep **Use WSL to run OPM Flow** disabled for this Windows build. Enable MPI if needed and use the bundled `bin/opm-flow/IntelMPI/Library/bin/mpiexec.exe`. Adjust the process and thread counts in the job settings. One MPI rank is used when MPI is disabled. See the [ResInsight OPM job settings documentation](https://resinsight.org/opm-flow-integration/jobproperties/index.html).

## Work with an existing input deck

OPM Flow accepts ECLIPSE-format simulation input, including a main `.DATA` file and any referenced `INCLUDE` files. The supported keywords and physics depend on the solver version. Check the [OPM Flow manual](https://opm-project.org/?page_id=955) for keyword details.

1. Keep the existing `.DATA` file and its referenced grid, property, PVT, schedule and other INCLUDE files together, preserving their relative paths.
2. Open the **Scripts/Jobs** tree using the code icon beside the Project Tree and Data Sources tabs. If it is hidden, enable it in **Windows → Windows → Scripts/Jobs**.
3. Right-click **Jobs** and choose **New OPM Flow Simulation...**.
4. Select the main `.DATA` file in the file dialog. ResInsight opens it using its OPM deck parser.
5. Select a separate, preferably empty, working folder for the generated deck and simulation output.
6. Select the new job. Review the **Input Data File**, **Working Folder**, process control, simulator options and parsing strictness in the property editor.
7. Click **Run** or right-click the job and choose **Run...**. The Messages window and job tree report progress and diagnostics. Use **Stop** to interrupt an active job.
8. When the run completes successfully, ResInsight loads the grid and available summary results automatically. The job and generated files remain accessible.

If a grid result is already loaded, the same new simulation command is available on its context menu when a corresponding `.DATA` file is stored next to the grid file with the same base name. A new job can also be created for a different DATA file. See [Create an OPM Flow Job](https://resinsight.org/opm-flow-integration/createnewjob/index.html) and [Running an OPM Flow Job](https://resinsight.org/opm-flow-integration/runningopmflowjobs/index.html).

The job writes a runnable copy of the input deck and referenced files to the working folder. The copy may have different formatting because the parsed deck is serialized again. Choose a separate folder so the original input remains intact. Enable **Pause before running OPM Flow** under the job's OPM Flow settings if you want to inspect the prepared files before launching the solver. Cancelling at that prompt keeps the prepared files for inspection.

The prepared deck uses full double-precision numeric serialization (up to 17 significant digits). The selected initial, restart and summary values agreed exactly with direct Flow simulations of the tested SPE1-style models. The working copies can be larger or take longer to write when arrays contain many repeated or high-precision values.

For large existing input models, the development machine successfully parsed and exported synthetic DATA files above 1 GB, including a 5-million-cell grid with 1 million active cells. The resulting models also passed native Flow dry runs. The largest dry run used about 4.45 GiB of physical working-set memory and 6.59 GiB of private memory in the simulator. The actual memory required depends on grid size, active cells, model data and solver configuration. Full production-scale simulation times and large-model interactive GUI performance need further validation.

**Compatibility with existing models:** use this job workflow for any external deck supported by the installed OPM Flow solver. The current Input form cannot reconstruct arbitrary `.DATA` files as editable form fields. The Black Oil and Coreflood templates create new models from their respective forms.

For an existing compositional deck, `flow_comp.exe` is also bundled in `bin/opm-flow/bin`. It can be selected as the external solver in the OPM preferences. The separately compiled compositional solver passed a native smoke run; the current model authoring form covers three-phase black-oil models.

## Create a model using Input

1. Choose **Input → Black Oil model**. The workspace starts with the authored three-phase SPE1-style METRIC example (oil, gas, water and dissolved gas).
2. Edit the parameters in the numbered tabs. Values and units are displayed in the form.

| Tab | Contents |
| --- | --- |
| Runspec | Title, dimensions, start date and physics |
| Grid | Cartesian sizes and tops, or a corner-point grid include |
| Petrophysics | Porosity and directional permeability |
| PVT | Water, oil and gas data and tables |
| Saturation functions | SWOF and SGOF tables |
| Equilibration | Pressure datum, contacts and dissolved gas initialization |
| Wells | Well locations, completions and producer/injector controls |
| Schedule | Simulation dates or time steps |

ECLIPSE repeat notation is supported by array fields. For example, `300*0.3` supplies a porosity of 0.3 for 300 cells. Editing the dimensions also requires corresponding array counts or compatible grid geometry.

3. Click **Validate / Preview** to check field values, array counts, dates, well references and the generated ECLIPSE deck. The **Deck preview** tab displays the text and **Validation diagnostics** shows any issues.
4. Click **Flow dry run** for a second check using the native simulator. This reads and initializes the generated model without advancing the simulation. The result appears in the diagnostics panel. The dry run uses a temporary directory, and **Cancel dry run** stops it.
5. Choose **Export deck...** to write the `.DATA` file to disk. A corner-point model also copies its geometry to `GRID.INC` in the same folder. The form accepts a single self-contained `.GRDECL` or `.INC` geometry file through **Grid → Grid type → Corner-point → Browse...**. Nested INCLUDE files are supported in the external job workflow, while the initial form geometry attachment requires the included grid file to be self-contained.
6. Choose **Run Flow...** to both save and simulate the validated model. Select the parent directory for the run.

For each run, the application creates a new local directory with a unique ID:

~~~
INPUT-<unique-id>/
  MODEL.DATA
  GRID.INC          (when corner-point geometry is supplied)
  results/
    MODEL.DATA      (the simulator's working copy)
    MODEL.EGRID
    MODEL.INIT
    MODEL.UNRST
    MODEL.SMSPEC
    MODEL.UNSMRY
    MODEL.ESMRY
    MODEL.PRT
~~~

The exact output extension set depends on the deck and solver output settings. The default example completes twelve monthly report steps and provides thirteen available grid-result time steps including the initial state.

The generated `.DATA` files are standard text decks suitable for later use with Flow or another simulator that supports their keywords. Export and retain the deck for reproducible model input. The `.rsp` project currently saves the resulting job and analysis state; the editable Black Oil form values are session-local and are not reconstructed automatically from an existing deck.

## Laboratory Coreflood template

Choose **Input → Coreflood model** to author a three-phase cylindrical core experiment. The defaults use a 6.59 cm long plug with a 3.81 cm diameter, 250 active cells, and 216 report intervals over 108 minutes. The form generates the ECLIPSE LAB deck. It accepts lengths in centimeters, absolute pressures in bar and time in seconds, and converts these into the solver's LAB units.

- Geometry supports horizontal or vertical orientation, an equal-area square cross-section or a circular ACTNUM mask with area correction.
- Rock and initial state, PVT and saturation tables are editable, including variable expressions and dissolved gas.
- Boundary controls support water or gas injection, BHP control and reservoir-volume rate control with BHP limits.
- Time and reporting specify the experiment duration, report interval and summary outputs.

Use **Validate / Preview** to inspect the generated deck, warnings, pore volume and active cell count. **Flow dry run**, **Export deck...** and **Run Flow...** use the same native simulator and result-loading workflow as Black Oil. The **Load LAB preset** button replaces the form with the alternative literal-LAB interpretation of the supplied case. **Save case...** and **Load case...** exchange editable Coreflood JSON files with the OPM Studio web editor. The generated simulator input remains available separately as `.DATA`.
