# Black Oil input template

The form manifest and placeholder deck are adapted from the owner's OPM Studio SPE1 template (railway-test, opm_templates/spe1_blackoil). The source is the authored template whose defaults represent SPE1 CASE1 (Odeh, 1981), converted to METRIC. The template is distributed here as project source; no reference test deck or simulation output is copied. The deck is a three-phase black-oil example (OIL/GAS/WATER + DISGAS).

The native C++ implementation consumes the manifest and the placeholder deck as Qt resources. It uses the project input form only; a generated deck is portable ECLIPSE text. Chart and date-generator metadata are reserved for later UI features.
