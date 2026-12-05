# RESLAM (ICRA 2019) - edge-based RGB-D SLAM, headless replication image.
#
# Build (from the repo root):
#   docker build --progress=plain -t osrr/fabianschenk__reslam:demo .
# Run the demo on TUM RGB-D sequences (extracted rgbd_dataset_* folders in /path/to/tum):
#   docker run --rm --name osrr_reslam -v /path/to/tum:/data osrr/fabianschenk__reslam:demo
#   (default runs fr1/desk; pass sequence names as arguments, e.g.
#    ... osrr/fabianschenk__reslam:demo rgbd_dataset_freiburg1_desk rgbd_dataset_freiburg3_structure_texture_far)
# If a sequence folder is missing, it is downloaded from cvg.cit.tum.de into /data.
# The demo runs RESLAM single-threaded (as recommended for reproducing paper numbers),
# evaluates ATE RMSE against groundtruth.txt (TUM evaluate_ate.py method) and prints
#   [demo] RESULT: PASS|FAIL
#
# Ubuntu 18.04: Eigen 3.3.4, Ceres 1.13 (built against the same Eigen) from apt.
# OpenCV 3.4.16 is built from source: apt's OpenCV 3.2 lacks cv::read(FileNode, std::string&, ...)
# used in System/System.cpp ("no matching function for call to 'read(cv::FileNode, std::string&, const char [1])'").
# The Pangolin viewer is disabled (-DWITH_PANGOLIN_VIEWER=OFF) so the binary runs headless.
FROM ubuntu:18.04

ARG DEBIAN_FRONTEND=noninteractive
ARG JOBS=6
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential cmake git patch ca-certificates curl \
        libjpeg-dev libpng-dev libtiff-dev zlib1g-dev libeigen3-dev libceres-dev libsuitesparse-dev \
        libgoogle-glog-dev libgflags-dev \
        libboost-system-dev libboost-filesystem-dev libboost-thread-dev \
        python3 python3-numpy \
    && rm -rf /var/lib/apt/lists/*

ARG OPENCV_VERSION=3.4.16
RUN curl -sfL https://github.com/opencv/opencv/archive/${OPENCV_VERSION}.tar.gz | tar xz -C /tmp \
    && mkdir /tmp/ocv-build && cd /tmp/ocv-build && cmake /tmp/opencv-${OPENCV_VERSION} -DCMAKE_BUILD_TYPE=Release \
         -DBUILD_LIST=core,imgproc,imgcodecs,highgui -DWITH_GTK=OFF -DWITH_QT=OFF -DWITH_FFMPEG=OFF \
         -DWITH_GSTREAMER=OFF -DWITH_V4L=OFF -DWITH_IPP=OFF -DWITH_OPENCL=OFF -DWITH_CUDA=OFF \
         -DBUILD_TESTS=OFF -DBUILD_PERF_TESTS=OFF -DBUILD_EXAMPLES=OFF -DBUILD_opencv_apps=OFF \
         -DBUILD_opencv_python2=OFF -DBUILD_opencv_python3=OFF -DBUILD_JAVA=OFF \
    && make -j${JOBS} install && ldconfig && cd / && rm -rf /tmp/opencv-* /tmp/ocv-build

COPY . /opt/RESLAM
WORKDIR /opt/RESLAM
# -march=native is hard-coded in CMakeLists.txt; it is kept (built and run on the same host).
# docker/headless.patch: without the Pangolin viewer there is no output wrapper, but
# System.cpp:225 and Mapper.cpp:494 dereference mOutputWrapper[0] -> segfault; guard both.
# LoopCloser.cpp calls cv::destroyAllWindows() unconditionally after a loop closure, which
# throws with a GUI-less OpenCV; only call it when the loop-closure debug images are enabled.
RUN patch -p1 < docker/headless.patch && mkdir -p build && cd build \
    && cmake .. -DCMAKE_BUILD_TYPE=Release -DWITH_PANGOLIN_VIEWER=OFF \
    && make -j${JOBS}

RUN chmod +x docker/run_demo.sh
ENTRYPOINT ["/opt/RESLAM/docker/run_demo.sh"]
