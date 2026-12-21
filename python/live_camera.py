"""
live_camera.py - the project pipeline, live on your webcam (runs on the laptop,
NOT on the FPGA).  All filter and palette maths comes from golden.py, so the
pixels match what the hardware would compute for the same 320x240 frame.

    pip install opencv-python numpy
    python python/live_camera.py                  (--camera 1 for a second camera)
    python python/live_camera.py --port COM5      (adds key U: send frame to the board,
                                                   needs: pip install pyserial)
Keys (click the video window first):
  1 Sobel X   2 Sobel Y   3 Gaussian   4 Sharpen
  5 Threshold 6 Histogram EQ           7 Gray copy
  P palette   O original  S split view G grid of everything
  M motion glow   F mirror   SPACE save picture   U send to board   Q quit
Inspection station (the practical application):
  T teach  - hold a GOOD part still in view; it watches 30 frames and learns the
             pass window (strong-edge count of Sobel X and Sobel Y, mean +- 3 sigma)
  I inspect on/off - each frame is judged PASS / FAIL (too few / too many edges),
             the same rule as control_fsm.v.  Needs T first.
"""
import argparse
import threading
import time

import cv2
import numpy as np

import golden as g

W, H = g.IMG_W, g.IMG_H
MODES = ["Sobel X", "Sobel Y", "Gaussian", "Sharpen", "Threshold", "Hist EQ", "Copy"]
EDGE_LIMIT = (W * H) // 32          # same as DENSITY_LIMIT in top.v
TEACH_FRAMES = 30                   # good frames watched when you press T
WINDOW_SIGMAS = 3.0                 # window = mean +- 3 sigma (and at least +-5 % of the mean)


def both_counts(gray):
    """Strong-edge pixel counts after Sobel X and Sobel Y (same as edge_density.v, threshold 128)."""
    return np.array([g.edge_count(g.conv(gray, 0), 128), g.edge_count(g.conv(gray, 1), 128)])


def learn_window(counts):
    """counts: (N, 2) array from good frames.  Returns (lo, hi), each [X, Y].
    Real cameras are noisier than the synthetic boards, so the half-width is at
    least 5 % of the mean."""
    counts = np.asarray(counts, dtype=float)
    mean, sd = counts.mean(axis=0), counts.std(axis=0, ddof=1)
    half = np.maximum(WINDOW_SIGMAS * sd, 0.05 * mean)
    return np.floor(mean - half).astype(int), np.ceil(mean + half).astype(int)


def judge(counts, win):
    """Same rule as control_fsm.v, for Sobel X and Y.  Returns (fail, text)."""
    lo, hi = win
    why = []
    for name, c, a, b in zip(("X", "Y"), counts, lo, hi):
        if c < a:
            why.append(f"Sobel {name}: too few edges ({c} < {a})")
        elif c > b:
            why.append(f"Sobel {name}: too many edges ({c} > {b})")
    return bool(why), "; ".join(why)


def process(gray, mode):
    if mode < 4:
        return g.conv(gray, mode)
    if mode == 4:
        return g.binarize(gray, 128)
    if mode == 5:
        return g.hist_eq(gray)
    return gray


def colour(gray, pal):
    """4 bits per channel like the ZedBoard VGA port; OpenCV wants BGR."""
    return (g.palette_rgb444(gray, pal) * 17)[..., ::-1].copy()


def text(img, s, pos, col=(255, 255, 255), size=0.5):
    cv2.putText(img, s, pos, cv2.FONT_HERSHEY_SIMPLEX, size, (0, 0, 0), 3, cv2.LINE_AA)
    cv2.putText(img, s, pos, cv2.FONT_HERSHEY_SIMPLEX, size, col, 1, cv2.LINE_AA)


def render(gray, st):
    """Returns the 960x720 picture to show."""
    if st["grid"]:
        tiles = []
        for m in range(len(MODES)):
            t = colour(process(gray, m), st["pal"])
            text(t, MODES[m], (8, 20))
            tiles.append(t)
        t = colour(gray, (st["pal"] + 2) % 4)
        text(t, g.PALETTES[(st["pal"] + 2) % 4][0] + " palette", (8, 20))
        tiles.append(t)
        sheet = np.vstack([np.hstack(tiles[0:3]), np.hstack(tiles[3:6]),
                           np.hstack(tiles[6:8] + [np.zeros_like(t)])])
        return sheet

    out = process(gray, st["mode"])
    # decision uses the processed image, before any display effects
    alert = st["mode"] < 2 and g.edge_count(out, 128) > EDGE_LIMIT
    if st["original"]:
        out = gray
    if st["motion"]:
        prev = st["prev"] if st["prev"] is not None else gray
        moved = np.where(np.abs(gray.astype(int) - prev) > 25, 255, 0)
        old = st["trail"] if st["trail"] is not None else np.zeros_like(gray)
        st["trail"] = np.maximum(moved, old.astype(int) - 20).clip(0).astype(np.uint8)
        out = np.maximum(out // 3, st["trail"])
    st["prev"] = gray

    view = colour(out, st["pal"])
    if st["split"]:
        view[:, :W // 2] = colour(gray, 0)[:, :W // 2]
        view[:, W // 2] = 255
    view = cv2.resize(view, (960, 720), interpolation=cv2.INTER_NEAREST)
    name = "Original" if st["original"] else MODES[st["mode"]]
    if st["motion"]:
        name += " + motion"
    text(view, f"{name} | {g.PALETTES[st['pal']][0]} | {st['fps']:.0f} fps", (12, 28), size=0.7)
    text(view, "FPGA convolution time/frame (simulated): parallel 0.77 ms, sequential 6.92 ms",
         (12, 706))
    if alert and not st["inspect"]:
        cv2.rectangle(view, (0, 0), (959, 719), (0, 0, 255), 8)
        text(view, "EDGE ALERT", (770, 34), (0, 0, 255), 0.9)
    if st["teach"] is not None:                       # learning the good-part window
        text(view, f"TEACHING: keep a GOOD part still ({len(st['teach'])}/{TEACH_FRAMES})",
             (12, 90), (0, 255, 255), 0.7)
    if st["inspect"]:
        if st["win"] is None:
            text(view, "INSPECT: press T first to teach a good part", (12, 90), (0, 255, 255), 0.7)
        else:
            fail, why = judge(both_counts(gray), st["win"])
            col = (0, 0, 255) if fail else (0, 200, 0)
            cv2.rectangle(view, (0, 0), (959, 719), col, 10)
            text(view, "FAIL" if fail else "PASS", (840, 40), col, 1.1)
            if fail:
                text(view, why, (12, 90), col, 0.6)
    return view


def send_to_board(port, rgb, st):
    try:
        import serial
        st["msg"] = "sending to board (about 20 s)..."
        with serial.Serial(port, 115200) as s:
            s.write(b"\xA5\x5A" + rgb.tobytes())
            s.flush()
        st["msg"] = "sent - check the VGA monitor"
    except Exception as e:
        st["msg"] = f"send failed: {e}"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--camera", type=int, default=0)
    ap.add_argument("--port")
    args = ap.parse_args()

    cap = cv2.VideoCapture(args.camera)
    if not cap.isOpened():
        raise SystemExit("Could not open the camera. Close other camera apps or try --camera 1.")

    st = dict(mode=0, pal=0, original=False, split=False, grid=False, motion=False,
              mirror=True, prev=None, trail=None, fps=0.0, msg="",
              teach=None, win=None, inspect=False)
    sender = None
    last = time.time()
    title = "Live FPGA pipeline (laptop model)"
    while True:
        ok, frame = cap.read()
        if not ok:
            print("Camera stopped giving frames.")
            break
        # crop to 4:3 so faces are not stretched, then resize like the board expects
        fh, fw = frame.shape[:2]
        cw, ch = min(fw, fh * 4 // 3), min(fh, fw * 3 // 4)
        frame = frame[(fh - ch) // 2:(fh + ch) // 2, (fw - cw) // 2:(fw + cw) // 2]
        frame = cv2.resize(frame, (W, H), interpolation=cv2.INTER_AREA)
        if st["mirror"]:
            frame = cv2.flip(frame, 1)
        rgb = frame[..., ::-1]
        gray = g.rgb2gray(rgb)
        if st["teach"] is not None:                   # collect good frames, then learn the window
            st["teach"].append(both_counts(gray))
            if len(st["teach"]) >= TEACH_FRAMES:
                st["win"] = learn_window(st["teach"])
                st["teach"] = None
                lo, hi = st["win"]
                st["msg"] = f"learned: X {lo[0]}..{hi[0]}  Y {lo[1]}..{hi[1]} - press I to inspect"
                print("window", lo.tolist(), hi.tolist())
        view = render(gray, st)

        now = time.time()
        st["fps"] = 0.9 * st["fps"] + 0.1 / max(now - last, 1e-6)
        last = now
        if st["msg"]:
            text(view, st["msg"], (12, 58))
        cv2.imshow(title, view)

        k = cv2.waitKey(1) & 0xFF
        c = chr(k).lower() if k < 128 else ""
        if c == "q" or k == 27 or cv2.getWindowProperty(title, cv2.WND_PROP_VISIBLE) < 1:
            break
        elif c and c in "1234567":
            st["mode"], st["original"], st["grid"] = int(c) - 1, False, False
        elif c == "p":
            st["pal"] = (st["pal"] + 1) % 4
        elif c == "o":
            st["original"] = not st["original"]
        elif c == "s":
            st["split"] = not st["split"]
        elif c == "g":
            st["grid"] = not st["grid"]
        elif c == "m":
            st["motion"], st["trail"] = not st["motion"], None
        elif c == "f":
            st["mirror"] = not st["mirror"]
        elif c == "t":
            st["teach"], st["msg"] = [], ""
        elif c == "i":
            st["inspect"] = not st["inspect"]
        elif c == " ":
            name = time.strftime("snap_%Y%m%d_%H%M%S.png")
            st["msg"] = "saved " + name if cv2.imwrite(name, view) else "save failed"
        elif c == "u":
            if not args.port:
                st["msg"] = "restart with --port COMx to send to the board"
            elif sender is None or not sender.is_alive():
                sender = threading.Thread(target=send_to_board,
                                          args=(args.port, rgb.copy(), st), daemon=True)
                sender.start()

    cap.release()
    cv2.destroyAllWindows()


if __name__ == "__main__":
    main()
