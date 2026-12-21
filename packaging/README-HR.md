# OPM Flow + ResInsight 0.1.0

Lokalno prijenosno razvojno izdanje za Windows x64.

## Pokretanje

1. Raspakirajte čitav ZIP u jednu mapu.
2. Dvostruko kliknite OPMResInsight.exe. Launcher automatski postavlja putanje do ugrađenog simulatora i lokalnog MPI runtimea, te isključuje WSL u OPM Flow postavkama ResInsighta.
3. U ResInsightu otvorite Scripts/Jobs, desnim klikom na Jobs odaberite New OPM Flow Simulation i zadajte DATA datoteku i novu izlaznu mapu. Primjer SPE1CASE1.DATA nalazi se u examples/.

Serijski/MPI način rada mijenja se u Edit > Preferences > OPM Flow. Launcher podržava i opcije --serial i --mpi. Opcija --empty pokreće prazan projekt. Broj procesa i niti određuje se u postavkama simulacije.

Program je spojen preko postojećeg ResInsight OPM Flow Job sustava. Engine radi kao nativni Windows proces. Za korištenje paketa nije potreban WSL. Launcher upisuje samo ResInsightove korisničke OPM Flow postavke; gdje su već postojale, putanje do enginea i MPI-ja bit će prilagođene ovoj kopiji paketa.

## Komponente

- ResInsight v2026.11.1, commit e37a42ef63a281f6faeca81efee982f13b337e28
- Native Windows OPM Flow snapshot master-2026-12-04, razvojna verzija 2027.04-pre
- Intel MPI runtime 2021.20.0 i modificirani libfabric 2.7.10
- Launcher 0.1.0, izgrađen MSVC 2022

Ovo izdanje koristi neslužbeni Windows build OPM Flow-a. Izvršavanje black-oil SPE1 modela iz ResInsighta provjereno je serijski i s dva MPI procesa. Numerička validacija je u tijeku.

## Izvori i licence

- ResInsight: https://github.com/OPM/ResInsight/tree/v2026.11.1
- OPM Flow Windows: https://github.com/GitPaean/opm_flow_windows/tree/master-2026-12-04
- Točno fiksirane OPM revizije: licenses/opm-source-revisions.json
- SPE1 model: https://github.com/OPM/opm-data/tree/master/spe1

Licence i upstream build napomene nalaze se u licenses/ i IntelMPI/. Paket je pripremljen za lokalno testiranje na ovom računalu. Za javnu distribuciju potrebno je provjeriti sve uvjete redistribucije runtimea i izvornog koda.


U examples/ se nalazi i 1D_COMP.DATA za compositional engine. Ta izvršna datoteka je eksperimentalna; smoke test je proveden kao zaseban CLI proces, a automatski odabir compositional enginea u ResInsightu još nije implementiran.
