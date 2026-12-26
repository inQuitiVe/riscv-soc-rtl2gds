#!/bin/bash
# The whole chip flow: synthesis (Yosys) -> place and route (OpenROAD) -> GDS (KLayout).
# Runs inside the tool container hpretl/iic-osic-tools:2025.12, see README.md.
#
#   ./run_flow.sh            all steps
#   ./run_flow.sh --synth    synthesis only
#   ./run_flow.sh --pr       place and route only, needs the netlist of --synth
#   ./run_flow.sh --gds      GDS only, needs the layout of --pr
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Link PDK if not present
IMAGE_PDK="/foss/pdks/ihp-sg13g2"
if [ ! -d "${ROOT}/ihp13/pdk" ] && [ -d "${IMAGE_PDK}" ]; then
    echo "[INFO] Linking image PDK"
    mkdir -p "${ROOT}/ihp13/pdk"
    ln -sfn "${IMAGE_PDK}" "${ROOT}/ihp13/pdk/ihp-sg13g2"
    trap 'rm -rf "${ROOT}/ihp13/pdk"' EXIT
fi

RUN_SYNTH=0
RUN_PR=0
RUN_GDS=0

if [ $# -eq 0 ]; then
    RUN_SYNTH=1; RUN_PR=1; RUN_GDS=1
fi

for arg in "$@"; do
    case "$arg" in
        --synth) RUN_SYNTH=1 ;;
        --pr)    RUN_PR=1 ;;
        --gds)   RUN_GDS=1 ;;
        --all)   RUN_SYNTH=1; RUN_PR=1; RUN_GDS=1 ;;
        *) echo "Unknown option: $arg"; exit 1 ;;
    esac
done

if [ $RUN_SYNTH -eq 1 ]; then
    echo "[1/3] Yosys synthesis"
    cd "${ROOT}/yosys"
    ./run_synthesis.sh --flist
    ./run_synthesis.sh --synth
    cd "${ROOT}"
fi

if [ $RUN_PR -eq 1 ]; then
    echo "[2/3] OpenROAD place and route"
    cd "${ROOT}/openroad"
    ./run_backend.sh --all
    cd "${ROOT}"
fi

if [ $RUN_GDS -eq 1 ]; then
    echo "[3/3] KLayout GDS"
    cd "${ROOT}/klayout"
    ./run_finishing.sh --gds --seal
    cd "${ROOT}"
fi

echo ""
echo "Done. Outputs:"
echo "  Netlist : yosys/out/croc_yosys.v"
echo "  Layout  : openroad/out/croc.odb, pictures in openroad/reports/"
echo "  Reports : yosys/reports/, openroad/reports/"
echo "  GDS     : klayout/out/croc.gds.gz"
