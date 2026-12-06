---
venue: ICRA
year: 2019
repo: fabianschenk__RESLAM
url: https://github.com/fabianschenk/RESLAM
commit: 2e71a57
paper: "RESLAM: A real-time robust edge-based SLAM system"
languages: C++
ros: none
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, docker/run_demo.sh, docker/tum_tools.py, docker/headless.patch
base_image: ubuntu:18.04
gpu_required: "no"
data: downloaded TUM RGB-D fr1/xyz (0.45 GB), fr1/desk2 (0.36 GB), fr1/desk (0.34 GB), fr3/long_office_household (1.5 GB, reused local copy)
demo: headless RESLAM (VO+LM+LC, upstream settings, single-threaded) on TUM RGB-D sequences, ATE RMSE vs groundtruth with a Python 3 port of TUM evaluate_ate, PASS if ATE < 10 cm
run_command: docker build --progress=plain -t osrr/fabianschenk__reslam:demo . && docker run --rm --name osrr_reslam -v /path/to/tum:/data osrr/fabianschenk__reslam:demo rgbd_dataset_freiburg1_xyz rgbd_dataset_freiburg1_desk2 rgbd_dataset_freiburg3_long_office_household
result: success
result_detail: ATE RMSE fr1/xyz 1.82 cm (paper 1.1), fr1/desk2 3.97 cm (paper 4.8; 298 KFs vs 299 in Table I), fr3/office 3.62 cm (paper 3.5), fr1/desk 2.71 cm (not in Table II; 223 KFs = Table I); 0 tracking losses, loops closed
fixes: OpenCV 3.4.16 from source (apt 3.2 lacks cv::read(FileNode,std::string&,...)); Pangolin disabled and docker/headless.patch guards mOutputWrapper[0] (segfault without viewer) and unconditional cv::destroyAllWindows (throws without GUI backend); Python 3 TUM associate/ATE tools (SVN URLs dead); YAML copies with local paths; associate.txt written in the sequence folder
image_size: 0.91 GB
build_minutes: 15
work_minutes: 110
date: "2026-12-05"
---

## Summary

RESLAM (edge-based RGB-D SLAM: distance-transform edge tracking, windowed BA, Fern-based
relocalisation/loop closure with a Ceres pose graph) builds in an Ubuntu 18.04 image with
Eigen 3.3.4 / Ceres 1.13 from apt and OpenCV 3.4.16 built from source, without the Pangolin
viewer. Two small viewer assumptions in the code had to be guarded with a build-time patch
(`docker/headless.patch`, applied inside the image; tracked files are untouched). Run with the
upstream `reslam_settings.yaml` (VO + local mapping + loop closure, single-threaded) and the
upstream TUM intrinsics files, the ATE RMSE on the TUM sequences of the paper's Table II is
close to the published "All" column (see Result).

## Repository

- Single CMake executable `RESLAM <settings.yaml> <dataset.yaml>`; C++14, `-O3 -march=native -fopenmp -Werror`.
- Dependencies: OpenCV 3, Eigen 3.3, Ceres >= 1.13, Boost, optional Pangolin; Sophus bundled.
- Input: TUM-style `associate.txt` in the dataset folder (`InputDatasetFolder + "/" + InputDatasetFile`); output `poses.txt` / `poses_kf.txt` in TUM format at `OutputPoseFileFolder`.
- Config files carry the authors' machine paths; README points to the TUM tools on `svncvpr.in.tum.de` (dead).
- No Dockerfile, no tests, no bundled data.

## Steps

1. Read README/CMake/main/System. Chose Ubuntu 18.04 (Eigen 3.3.4 that matches apt Ceres 1.13 —
   README known issue #2/#3 is an Eigen/Ceres mismatch segfault), `-DWITH_PANGOLIN_VIEWER=OFF`.
2. First build with apt OpenCV 3.2 failed:
   `System.cpp:97: error: no matching function for call to 'read(cv::FileNode, std::string&, const char [1])'`
   (overload added in OpenCV 3.3+). Fix: build OpenCV 3.4.16 (core, imgproc, imgcodecs, highgui; no GUI backend) from source.
   First attempt used `cmake -S/-B` which CMake 3.10 lacks; switched to `mkdir && cd`.
3. Wrote `docker/tum_tools.py` (Python 3 port of TUM `associate.py` and `evaluate_ate.py`: greedy
   timestamp association with 0.02 s tolerance, Horn alignment, translational RMSE) and
   `docker/run_demo.sh` (download sequence if missing, associate, YAML copies with local paths, run, evaluate).
4. First run: `Could not open file list: /data/<seq>//tmp/...associate.txt` — the dataset file is
   relative to the dataset folder; associate.txt is now written into the sequence folder (as the README does).
5. Segfault (gdb): `System.cpp:225 mOutputWrapper[0]->addGtTrajectory(mGtPoses)` and then
   `Mapper.cpp:494 mOutputWrapper[0]->publishCompleteTrajectory(...)`: the code indexes the
   viewer output wrapper unconditionally, which is empty without Pangolin. Guarded both with
   `!mOutputWrapper.empty()` in `docker/headless.patch`.
6. Abort after the first loop closure: `OpenCV(3.4.16) window.cpp:652: error: The function is not implemented`,
   thrown by an unconditional `cv::destroyAllWindows()` in `LoopCloser.cpp:333/350`. The patch
   only calls it when `LoopClosureDebugShowTransformationImages` is set (it is 0 in the upstream settings).
7. Runs succeeded on fr1/xyz, fr3/long_office_household, fr1/desk2 and fr1/desk (the last one downloaded inside the container).
   All algorithm parameters are the upstream ones; only paths and `InputReadNFrames` (1500 -> 100000, no sequence is cut) were changed.

## Result

ATE RMSE (cm), RESLAM "All" (VO+LM+LC), upstream settings, single-threaded:

| Sequence | frames | KFs | loops | tracking losses | ATE (this run) | Paper Table II (All) |
|---|---|---|---|---|---|---|
| fr1/xyz | 792 | 231 | 27 | 0 | 1.82 | 1.1 |
| fr1/desk2 | 620 | 298 | 9 | 0 | 3.97 | 4.8 |
| fr3/office (long_office_household) | 2488 | 418 | 8 | 0 | 3.62 | 3.5 |
| fr1/desk | 573 | 223 | 5 | 0 | 2.71 | - (Table I only) |

Paper Table I reports 299 created KFs for fr1/desk2 (here 298) and 223 for fr1/desk (here 223, identical).

Excerpt (fr1/xyz):

```
[demo] running RESLAM on rgbd_dataset_freiburg1_xyz (792 frames)
INF|main.cpp[main,87]: Thanks for using RESLAM!
[demo] RESLAM exit code 0, wall time 30 s
[demo] poses: 792 frames, 231 keyframes
compared_pose_pairs 790 pairs
absolute_translational_error.rmse 0.018218 m
[demo] rgbd_dataset_freiburg1_xyz ATE RMSE = 0.018218 m
[demo] RESULT: PASS
```

Excerpt (fr3/office, fr1/desk2):

```
[demo] running RESLAM on rgbd_dataset_freiburg3_long_office_household (2488 frames)
[demo] RESLAM exit code 0, wall time 76 s
[demo] poses: 2488 frames, 418 keyframes
absolute_translational_error.rmse 0.036203 m
[demo] RESULT: PASS
[demo] running RESLAM on rgbd_dataset_freiburg1_desk2 (620 frames)
[demo] RESLAM exit code 0, wall time 21 s
[demo] poses: 620 frames, 298 keyframes
absolute_translational_error.rmse 0.039726 m
```

Excerpt (fr1/desk, downloaded inside the container):

```
[demo] downloading rgbd_dataset_freiburg1_desk ...
[demo] running RESLAM on rgbd_dataset_freiburg1_desk (573 frames)
[demo] RESLAM exit code 0, wall time 25 s
[demo] poses: 573 frames, 223 keyframes
absolute_translational_error.rmse 0.027117 m
[demo] rgbd_dataset_freiburg1_desk ATE RMSE = 0.027117 m
[demo] SUMMARY: rgbd_dataset_freiburg1_desk2:ATE=0.039726m rgbd_dataset_freiburg1_desk:ATE=0.027117m
[demo] RESULT: PASS
```

Runtime ~26-33 frames/s on this CPU, consistent with the paper's "real-time at 30-35 Hz".

## How to reproduce

```bash
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/fabianschenk__RESLAM.git
cd fabianschenk__RESLAM
docker build --progress=plain -t osrr/fabianschenk__reslam:demo .
mkdir -p /path/to/tum
# sequences are downloaded into /data if missing (cvg.cit.tum.de)
docker run --rm --name osrr_reslam -v /path/to/tum:/data osrr/fabianschenk__reslam:demo \
    rgbd_dataset_freiburg1_xyz rgbd_dataset_freiburg1_desk2 rgbd_dataset_freiburg3_long_office_household
# default (no args): rgbd_dataset_freiburg1_desk. ATE_MAX=<m> changes the PASS threshold.
# outputs (poses, logs, yaml copies) in /tmp/reslam_out inside the container; mount it to keep them.
```

## Limitations / notes

- No viewer: Pangolin is disabled; the headless patch only touches viewer/debug-window calls, not the algorithm.
- fr2 sequences and ICL-NUIM were not run (fr2/desk and fr2/xyz are 2+ GB; size limit). fr1/desk is not in Table II, only in Table I.
- `-march=native` is hard-coded in CMakeLists.txt; the image is tuned to the build host's CPU.
- ATE is computed with a Python 3 re-implementation of TUM `evaluate_ate.py` (same association and Horn alignment); the original tool URL is dead.
- The TUM download server was slow (~0.2-0.5 MB/s) during this run.
- fr3/office reused a local copy of the sequence; runs are single-threaded (`SystemMultiThreading: 0`) as recommended by the README for reproducible numbers.
