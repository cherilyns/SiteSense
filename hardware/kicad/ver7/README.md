# SiteSense final KiCad project — revision 7

Open `eecs473_project.kicad_pro` in KiCad 10.0, then open the schematic or PCB.
Install KiCad's standard symbol, footprint, and 3D-model libraries.

This is the revision-7 project corresponding to the firmware's ver7 PCB pin map.
The project, routed board, top-level schematic, and five hierarchical sheets are
copied unchanged from the final numbered revision-7 source folder. Original
source-file SHA-256 hashes are in `SOURCE_SHA256.json`.

## Included files

- `eecs473_project.kicad_pro`: project configuration.
- `eecs473_project.kicad_pcb`: routed PCB layout.
- `eecs473_project.kicad_sch`: top-level schematic.
- `Sensors.kicad_sch`, `Solar_Irradiance_Sensor.kicad_sch`,
  `Processor.kicad_sch`, `PowerSupply.kicad_sch`, `SD_Card.kicad_sch`:
  the five linked schematic sheets.
- `libraries/`, `sym-lib-table`, and `fp-lib-table`: project-local custom
  symbols and footprints, using relative paths for portability.

Custom symbols are extracted from the saved schematic caches; custom footprints
are extracted from the saved PCB. This preserves the definitions actually used
by this revision. Standard KiCad libraries are supplied by the KiCad installation.
The board's existing standard 3D-model references remain unchanged.

Editor preferences, locks, backup archives, unused `_old` sheets, and unrelated
drafts are excluded. This source snapshot does not record physical assembly
rework or claim that the design passes every ERC/DRC check.

Third-party component/library definitions retain their original authorship and
terms. This upload does not grant a new license to those definitions; see the
repository's licensing documentation for the project policy.
