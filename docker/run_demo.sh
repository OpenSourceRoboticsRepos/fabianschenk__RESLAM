#!/bin/bash
# Headless RESLAM demo: run on TUM RGB-D sequences, evaluate ATE, print [demo] RESULT.
# Usage: run_demo.sh [seq ...]   (default: rgbd_dataset_freiburg1_desk); data under /data.
set -u
DATA=${DATA:-/data}
ROOT=/opt/RESLAM
OUT=${OUT:-/tmp/reslam_out}
# Pass ATE threshold (m): generous sanity bound, paper values are a few cm.
ATE_MAX=${ATE_MAX:-0.10}
SEQS=("$@")
[ ${#SEQS[@]} -eq 0 ] && SEQS=(rgbd_dataset_freiburg1_desk)
mkdir -p "$OUT"
status=PASS
summary=""
for seq in "${SEQS[@]}"; do
  dir="$DATA/$seq"
  if [ ! -f "$dir/rgb.txt" ]; then
    fr=$(echo "$seq" | sed -E 's/rgbd_dataset_(freiburg[0-9]).*/\1/')
    echo "[demo] downloading $seq ..."
    curl -sfL "https://cvg.cit.tum.de/rgbd/dataset/$fr/$seq.tgz" | tar xz -C "$DATA" || { echo "[demo] download failed: $seq"; status=FAIL; continue; }
  fi
  # RESLAM reads InputDatasetFolder + "/" + InputDatasetFile, so associate.txt goes into the sequence folder (as in the README).
  python3 $ROOT/docker/tum_tools.py associate "$dir/rgb.txt" "$dir/depth.txt" > "$dir/associate.txt"
  case "$seq" in
    *freiburg1*) base=dataset_tum1.yaml ;;
    *freiburg2*) base=dataset_tum2.yaml ;;
    *) base=dataset_tum3.yaml ;;
  esac
  # Dataset yaml: upstream intrinsics and parameters, only paths and frame cap changed.
  sed -e "s#^InputDatasetFolder:.*#InputDatasetFolder: \"$dir\"#" \
      -e "s#^InputDatasetFile:.*#InputDatasetFile: \"associate.txt\"#" \
      -e "/^#InputDatasetFolder/d" \
      -e "s#^InputReadNFrames:.*#InputReadNFrames: 100000#" \
      $ROOT/config_files/$base > "$OUT/${seq}_dataset.yaml"
  mkdir -p "$OUT/$seq"
  sed -e "s#^OutputPoseFileFolder:.*#OutputPoseFileFolder: \"$OUT/$seq/\"#" \
      $ROOT/config_files/reslam_settings.yaml > "$OUT/${seq}_settings.yaml"
  echo "[demo] running RESLAM on $seq ($(wc -l < "$dir/associate.txt") frames)"
  t0=$(date +%s)
  $ROOT/build/RESLAM "$OUT/${seq}_settings.yaml" "$OUT/${seq}_dataset.yaml" > "$OUT/${seq}.log" 2>&1
  rc=$?
  t1=$(date +%s)
  tail -n 5 "$OUT/${seq}.log"
  echo "[demo] RESLAM exit code $rc, wall time $((t1-t0)) s"
  if [ ! -s "$OUT/$seq/poses.txt" ]; then
    echo "[demo] no poses written for $seq"; status=FAIL; summary="$summary $seq:no_poses"; continue
  fi
  echo "[demo] poses: $(wc -l < "$OUT/$seq/poses.txt") frames, $(wc -l < "$OUT/$seq/poses_kf.txt") keyframes"
  python3 $ROOT/docker/tum_tools.py ate "$dir/groundtruth.txt" "$OUT/$seq/poses.txt" | tee "$OUT/${seq}_ate.txt"
  rmse=$(awk '/rmse/{print $2}' "$OUT/${seq}_ate.txt")
  echo "[demo] $seq ATE RMSE = $rmse m"
  summary="$summary $seq:ATE=${rmse}m"
  awk -v r="$rmse" -v m="$ATE_MAX" 'BEGIN{exit !(r!="" && r<m)}' || status=FAIL
done
echo "[demo] SUMMARY:$summary"
echo "[demo] RESULT: $status"
[ "$status" = PASS ]
