#!/usr/bin/env python3
"""Monako 2026 R6 replay verisi için tek seferlik düzeltme.

OpenF1 `location` ve Formula1Dashboard `Position.z` akışı bu yarışta yalnızca
yarışın ilk ~10 dakikasında gerçek koordinat taşıyor; geri kalanı 0/yok.
Bu betik OpenF1 `car_data` hızını pist çizgisi boyunca mesafeye çevirerek
tüm yarış için x/y üretir, gerçek konumun olduğu ilk pencereyi korur ve
mevcut build_replay hattıyla r06-R.json.gz dosyasını yazar.

Diğer yarışlara / genel üretim hattına dokunmaz.
"""

from __future__ import annotations

import argparse
from pathlib import Path
from typing import Any

import numpy as np
import pandas as pd

import build_replay as br

YEAR = 2026
ROUND = 6
CODE = "R"
SESSION_KEY = 11299  # OpenF1: 2026 Monaco Grand Prix - Race


def _track_geometry(track: dict[str, list[int]]) -> tuple[np.ndarray, np.ndarray, np.ndarray, float]:
    """Pist çizgisini kapalı polyline'a çevirir, kümülatif uzunluğu döner."""
    xs = np.asarray(track["x"], dtype=float)
    ys = np.asarray(track["y"], dtype=float)
    ok = np.isfinite(xs) & np.isfinite(ys)
    xs, ys = xs[ok], ys[ok]
    if len(xs) < 10:
        raise br.IncompleteData("Pist cizgisi cok kisa.")
    if np.hypot(xs[0] - xs[-1], ys[0] - ys[-1]) > 0:
        xs = np.append(xs, xs[0])
        ys = np.append(ys, ys[0])
    cum = np.concatenate(([0.0], np.cumsum(np.hypot(np.diff(xs), np.diff(ys)))))
    length = float(cum[-1])
    if length <= 0:
        raise br.IncompleteData("Pist cizgisi uzunlugu sifir.")
    return xs, ys, cum, length


def _point_at(points: tuple[np.ndarray, np.ndarray], cum: np.ndarray, length: float,
              frac: float) -> tuple[float, float]:
    xs, ys = points
    d = float(np.clip(frac, 0.0, 0.999999)) * length
    i = int(np.clip(np.searchsorted(cum, d, side="right") - 1, 0, len(cum) - 2))
    span = cum[i + 1] - cum[i]
    w = 0.0 if span <= 0 else (d - cum[i]) / span
    return float(xs[i] * (1 - w) + xs[i + 1] * w), float(ys[i] * (1 - w) + ys[i + 1] * w)


def _nearest_frac(points: tuple[np.ndarray, np.ndarray], cum: np.ndarray, length: float,
                  x: float, y: float) -> float:
    xs, ys = points
    i = int(np.nanargmin((xs - x) ** 2 + (ys - y) ** 2))
    return float(cum[i] / length)


def _start_phase(raw: br.RawSession, points: tuple[np.ndarray, np.ndarray],
                 cum: np.ndarray, length: float, t0: float) -> float:
    """Yarış başlangıcına en yakın gerçek konumu pist üzerindeki faza çevirir."""
    for pos in raw.pos.values():
        if pos is None or "X" not in pos.columns or "Y" not in pos.columns:
            continue
        t = br._seconds(pos["SessionTime"])
        x = pd.to_numeric(pos["X"], errors="coerce").to_numpy(dtype=float, na_value=np.nan)
        y = pd.to_numeric(pos["Y"], errors="coerce").to_numpy(dtype=float, na_value=np.nan)
        good = np.isfinite(t) & np.isfinite(x) & np.isfinite(y) & ((np.abs(x) > 1e-6) | (np.abs(y) > 1e-6))
        if int(good.sum()) < 50:
            continue
        times, xs, ys = t[good], x[good], y[good]
        j = int(np.argmin(np.abs(times - t0)))
        if abs(times[j] - t0) < 120:
            return _nearest_frac(points, cum, length, xs[j], ys[j])
    return 0.0


def _synthesize(raw: br.RawSession, track: dict[str, list[int]]) -> dict[str, pd.DataFrame]:
    """Her pilot için hız integrali + pist çizgisi ile 2 Hz konum üretir."""
    xs, ys, cum, length = _track_geometry(track)
    points = (xs, ys)
    t0, t1 = br.race_window(raw.laps)
    phase = _start_phase(raw, points, cum, length, t0)

    synthesized: dict[str, pd.DataFrame] = {}
    for result in raw.results:
        num = result["number"]
        car = raw.car.get(num)
        if car is None or len(car) < 2 or "Speed" not in car.columns:
            continue
        t_car = br._seconds(car["SessionTime"])
        speed = pd.to_numeric(car["Speed"], errors="coerce").to_numpy(dtype=float, na_value=np.nan)
        ok = np.isfinite(t_car) & np.isfinite(speed) & (t_car >= t0) & (t_car <= t1)
        t, v = t_car[ok], np.clip(speed[ok], 0.0, 400.0) / 3.6  # km/sa -> m/s
        if len(t) < 10:
            continue

        laps = raw.laps[raw.laps["DriverNumber"] == num]
        starts = br._seconds(laps["LapStartTime"])
        ends = br._seconds(laps["Time"])
        windows = []
        for start, end in zip(starts, ends):
            if np.isfinite(start) and np.isfinite(end) and end > start + 5 and end >= t0 and start <= t1:
                windows.append((max(start, t0), min(end, t1)))
        if not windows:
            continue

        times: list[float] = []
        out_x: list[float] = []
        out_y: list[float] = []
        for start, end in windows:
            inside = (t >= start) & (t <= end)
            if int(inside.sum()) < 5:
                continue
            ts = np.concatenate(([start], t[inside], [end]))
            vs = np.concatenate(([v[inside][0]], v[inside], [v[inside][-1]]))
            step = np.maximum(vs[1:] + vs[:-1], 0.0) / 2.0 * np.diff(ts)
            dist = np.concatenate(([0.0], np.cumsum(step)))
            total = float(dist[-1])
            if not np.isfinite(total) or total <= 1:
                continue
            frac = (phase + dist / total) % 1.0
            frac[-1] = 0.999999
            for f in frac:
                px, py = _point_at(points, cum, length, f)
                out_x.append(px)
                out_y.append(py)
            times.extend(ts.tolist())

        if len(times) < 10:
            continue
        synthesized[num] = pd.DataFrame({
            "SessionTime": pd.to_timedelta(times, unit="s"),
            "X": out_x,
            "Y": out_y,
        })
    return synthesized


def _merge_with_real(raw: br.RawSession, synthesized: dict[str, pd.DataFrame]) -> dict[str, pd.DataFrame]:
    """Gerçek konumun olduğu ilk pencereyi korur, sonrasını sentetikle doldurur."""
    merged: dict[str, pd.DataFrame] = {}
    for num, pos in raw.pos.items():
        if pos is None or "X" not in pos.columns or "Y" not in pos.columns:
            continue
        t = br._seconds(pos["SessionTime"])
        x = pd.to_numeric(pos["X"], errors="coerce").to_numpy(dtype=float, na_value=np.nan)
        y = pd.to_numeric(pos["Y"], errors="coerce").to_numpy(dtype=float, na_value=np.nan)
        good = np.isfinite(t) & np.isfinite(x) & np.isfinite(y) & ((np.abs(x) > 1e-6) | (np.abs(y) > 1e-6))
        real = pos.loc[good, ["SessionTime", "X", "Y"]].copy()
        fake = synthesized.get(str(num))
        if fake is None:
            if len(real):
                merged[str(num)] = real
            continue
        if len(real):
            last = real["SessionTime"].max()
            fake = fake[fake["SessionTime"] > last]
            merged[str(num)] = pd.concat([real, fake], ignore_index=True).sort_values("SessionTime")
        else:
            merged[str(num)] = fake
    for num, fake in synthesized.items():
        merged.setdefault(num, fake)
    return merged


def build(out_dir: Path, hz: int = br.DEFAULT_HZ) -> dict[str, Any]:
    session = br._resolve_session(YEAR, ROUND, CODE)
    if int(session.get("session_key") or -1) != SESSION_KEY:
        raise br.IncompleteData(
            f"Beklenen seans {SESSION_KEY}, bulunan {session.get('session_key')}. "
            "Monaco 2026 R6 degismis; betik calistirilmadi."
        )

    raw = br.load_raw(YEAR, ROUND, CODE)
    track = br.track_outline(raw)  # gerçek konumun olduğu kısa pencereden pist çizgisi
    raw.pos = _merge_with_real(raw, _synthesize(raw, track))

    # build_payload pist çizgisini raw.pos'dan yeniden çıkarır; sentez bu çizgiye
    # göre yapıldığı için dosyaya da aynı çizgiyi yazdırıyoruz.
    original_outline = br.track_outline
    br.track_outline = lambda _raw, max_points=br.TRACK_MAX_POINTS: track
    try:
        entry, kind = br.build_and_write(raw, out_dir, hz=hz, min_duration=600.0)
    finally:
        br.track_outline = original_outline
    if kind != "replay":
        raise br.IncompleteData("Replay yerine yalnizca pist cizgisi uretildi.")
    return entry


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Monaco 2026 R6 replay verisini uretir (tek seferlik).")
    parser.add_argument("--out", default="data/replay")
    parser.add_argument("--hz", type=int, default=br.DEFAULT_HZ)
    args = parser.parse_args(argv)

    entry = build(Path(args.out), hz=args.hz)
    print(f"Monaco 2026 R6 replay hazir: {entry['file']} "
          f"({entry['bytes']} bayt, {entry['duration']} sn)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
