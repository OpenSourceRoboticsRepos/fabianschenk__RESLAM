# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

RESLAM (Schenk & Fraundorfer, ICRA 2019): a real-time, edge-based RGB-D SLAM system. Canny edges + depth are tracked frame-to-keyframe by minimising distance-transform residuals (coarse-to-fine, 3 levels, Huber weights), refined in a sliding-window bundle adjustment over edge depths, poses and intrinsics (Local Mapper), and made globally consistent with a Fern-based relocaliser/loop detector and a Ceres pose graph. Input is an offline dataset (TUM RGB-D / ICL-NUIM style `associate.txt`); output is a TUM-format trajectory (`poses.txt`, `poses_kf.txt`). Research code, no longer maintained.

## Architecture

Single executable `RESLAM` (CMake, C++14, `-O3 -march=native -fopenmp -Werror`):

```
main.cpp                 RESLAM <settings.yaml> <dataset.yaml>; optional Pangolin viewer thread
System/System.*          reads both YAML files into SystemSettings, main frame loop, writes poses at the end
System/Tracker.*         edge/distance-transform tracking (VO)
System/LocalMapper.*, WindowedOptimizer.*, Utils/Accumulated*Hessian.*, Utils/CoarseDistanceMap.*
                         windowed BA over active edges (DSO-style Schur complement)
System/Mapper.*          keyframe bookkeeping, marginalisation, outputPoses()
Relocaliser/             FernRelocLib (from InfiniTAM), LoopCloser, ceresloopcloser (Ceres pose graph)
IOWrapper/Input.*        TUM dataset reader: InputDatasetFolder + "/" + InputDatasetFile (associate.txt), groundtruth.txt
GUI/Pangolin/            optional DSO-derived viewer (WITH_PANGOLIN_VIEWER, ON by default)
thirdparty/Sophus        bundled Sophus
config_files/            reslam_settings.yaml (algorithm), dataset_tum{1,2,3}.yaml / dataset_icl.yaml (intrinsics + paths)
```

Key settings: `SystemMultiThreading: 0` (README: multithreading makes results non-deterministic), `OutputPoseFileFolder` (prefix, must end with `/`), `InputReadNFrames` (frame cap), `EnableLocalMapping` / `EnableLoopClosure` / `EnableRelocaliser` (paper's VO / LM / LC ablations).

## Build / run (native)

Requires OpenCV 3, Eigen 3.3 (same version as Ceres was built with, otherwise segfaults, issues #2/#3), Ceres >= 1.13, Boost, optionally Pangolin.

```bash
mkdir build && cd build && cmake .. -DWITH_PANGOLIN_VIEWER=OFF && make -j6
python associate.py DATA/rgb.txt DATA/depth.txt > DATA/associate.txt   # TUM tools
build/RESLAM config_files/reslam_settings.yaml config_files/dataset_tum1.yaml
```

Paths in the shipped YAML files are the authors' machine paths; edit `InputDatasetFolder` and `OutputPoseFileFolder`.

## Docker

Replication files (untracked): `Dockerfile`, `docker/run_demo.sh`, `docker/tum_tools.py`, `docker/headless.patch`.

- Base `ubuntu:18.04`: apt Eigen 3.3.4 + Ceres 1.13 (consistent Eigen); OpenCV 3.4.16 built from source (apt 3.2 lacks `cv::read(FileNode, std::string&, ...)`); no Pangolin (headless).
- `docker/headless.patch` (applied at image build): guards `mOutputWrapper[0]` in System.cpp/Mapper.cpp (empty without viewer -> segfault) and the unconditional `cv::destroyAllWindows()` in LoopCloser.cpp (throws without a GUI backend).
- Verified ATE RMSE: fr1/xyz 1.8 cm, fr1/desk 2.7 cm, fr1/desk2 4.0 cm, fr3/long_office_household 3.6 cm (paper: 1.1 / - / 4.8 / 3.5).
- `docker/run_demo.sh [seq ...]`: for each TUM sequence under `/data` (downloaded from cvg.cit.tum.de if missing) it builds `associate.txt`, writes patched copies of the YAML files (paths only, upstream parameters), runs RESLAM, computes ATE RMSE against `groundtruth.txt` and prints `[demo] RESULT: PASS|FAIL` (PASS if every ATE < `ATE_MAX`, default 0.10 m).
- `docker/tum_tools.py`: Python 3 port of TUM `associate.py` and `evaluate_ate.py` (original SVN URLs are dead).

```bash
docker build --progress=plain -t osrr/fabianschenk__reslam:demo .
docker run --rm --name osrr_reslam -v /path/to/tum:/data osrr/fabianschenk__reslam:demo \
    rgbd_dataset_freiburg1_xyz rgbd_dataset_freiburg1_desk2
```

<!-- osrr-prebuilt-image -->
- Prebuilt image (instead of building): the fork's GitHub Actions workflow (`.github/workflows/osrr-docker.yml`)
  builds this Dockerfile on every push to `osrr-replication` and publishes it as a public package (linux/amd64):
  `docker pull ghcr.io/opensourceroboticsrepos/fabianschenk__reslam:demo`
  `docker tag ghcr.io/opensourceroboticsrepos/fabianschenk__reslam:demo osrr/fabianschenk__reslam:demo`
  then use the same `docker run` command as above. The demo itself still runs locally (data/GPU as noted above).
