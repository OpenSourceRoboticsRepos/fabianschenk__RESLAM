#!/usr/bin/env python3
"""Python 3 re-implementation of the TUM RGB-D benchmark tools used by RESLAM:
associate.py (rgb/depth association) and evaluate_ate.py (ATE RMSE after Horn
alignment, same method/defaults: max_difference=0.02 s, offset 0, scale 1).
The original svncvpr.in.tum.de URLs in the README are dead and the scripts are Python 2.

  tum_tools.py associate rgb.txt depth.txt > associate.txt
  tum_tools.py ate groundtruth.txt estimate.txt
"""
import sys
import numpy as np


def read_file_list(filename):
    out = {}
    for line in open(filename):
        line = line.replace(",", " ").replace("\t", " ").strip()
        if not line or line.startswith("#"):
            continue
        parts = [p for p in line.split(" ") if p]
        out[float(parts[0])] = parts[1:]
    return out


def associate(first, second, offset=0.0, max_difference=0.02):
    first_keys = list(first.keys())
    second_keys = list(second.keys())
    cands = [(abs(a - (b + offset)), a, b) for a in first_keys for b in second_keys
             if abs(a - (b + offset)) < max_difference]
    cands.sort()
    fk, sk = set(first_keys), set(second_keys)
    matches = []
    for diff, a, b in cands:
        if a in fk and b in sk:
            fk.remove(a)
            sk.remove(b)
            matches.append((a, b))
    matches.sort()
    return matches


def align(model, data):
    """Horn's closed-form alignment (as in TUM evaluate_ate.py). model,data: 3xN."""
    model_zc = model - model.mean(1, keepdims=True)
    data_zc = data - data.mean(1, keepdims=True)
    W = np.zeros((3, 3))
    for c in range(model.shape[1]):
        W += np.outer(model_zc[:, c], data_zc[:, c])
    U, d, Vh = np.linalg.svd(W.transpose())
    S = np.eye(3)
    if np.linalg.det(U) * np.linalg.det(Vh) < 0:
        S[2, 2] = -1
    rot = U @ S @ Vh
    trans = data.mean(1, keepdims=True) - rot @ model.mean(1, keepdims=True)
    model_aligned = rot @ model + trans
    err = model_aligned - data
    trans_error = np.sqrt(np.sum(err * err, 0))
    return rot, trans, trans_error


def ate(gt_file, est_file):
    gt = read_file_list(gt_file)
    est = read_file_list(est_file)
    matches = associate(gt, est)
    if len(matches) < 2:
        raise SystemExit("Couldn't find matching timestamp pairs")
    first_xyz = np.array([[float(v) for v in gt[a][0:3]] for a, b in matches]).T
    second_xyz = np.array([[float(v) for v in est[b][0:3]] for a, b in matches]).T
    _, _, e = align(second_xyz, first_xyz)
    print("compared_pose_pairs %d pairs" % len(e))
    print("absolute_translational_error.rmse %f m" % np.sqrt(np.dot(e, e) / len(e)))
    print("absolute_translational_error.mean %f m" % np.mean(e))
    print("absolute_translational_error.median %f m" % np.median(e))
    print("absolute_translational_error.max %f m" % np.max(e))


if __name__ == "__main__":
    if sys.argv[1] == "associate":
        a, b = read_file_list(sys.argv[2]), read_file_list(sys.argv[3])
        for x, y in associate(a, b):
            print("%f %s %f %s" % (x, " ".join(a[x]), y, " ".join(b[y])))
    elif sys.argv[1] == "ate":
        ate(sys.argv[2], sys.argv[3])
