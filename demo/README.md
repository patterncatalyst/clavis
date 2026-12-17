# Demo

The demo-control scripts that drive the clavis walkthrough across the three
build and delivery repos, one step at a time, following the plan's S0→S12 arc.

The scripts orchestrate the live run on OpenShift Local (CRC): bring up the
cluster and operators, build and sign in the Java lane, carry the artifact
across the air gap to the Python lane, scan and gate, deliver through Argo CD
and Rollouts, and observe the loop close when the scanner confirms the fixed
image is running. Each step prints what it is about to do and whether it is
**CRC-provable** or **needs-FIPS-cluster**, so the walkthrough is legible when
driven live or read as a script.

The scripts live here, separate from the three repos they orchestrate, so the
demo narrative is not tangled into the build and delivery code.

Not yet written; this directory is the reserved home for it. The live run is
filled in when the CRC 5 cluster is up (plan Band 2 is deferred until then).
