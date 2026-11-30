#!/usr/bin/env python3
"""Print metadata about a geodata file as JSON. Read-only, never renders.

Called by GeoVim's Telescope previewer. Deliberately cheap: this runs on every
cursor move in the picker, so it must not load geometry into memory.

Two engines:

  pyogrio   preferred. Bundles GDAL in its wheels, so it reads GeoJSON, KML, GPX,
            shapefile, GeoPackage, TopoJSON with no system GDAL. Gives feature
            count, bbox, CRS and schema in one call.
  stdlib    fallback when pyogrio is not importable, so the preview still says
            something useful on a bare Python. Format-specific, best-effort.

Output (stdout, single JSON object) — fields are omitted when unknown, never
null-filled, so the Lua side can tell "no data" from "zero":

    {"format","bytes","rows","fields","geometry","bbox","crs","engine","notes"}

Exit code is 0 whenever JSON was produced, including on parse errors — the
error is reported inside "notes" so the previewer never shows a blank pane.
"""

import json
import os
import sys

MAX_FULL_PARSE = 64 * 1024 * 1024  # don't json.load() anything bigger
SAMPLE_COORDS = 50000  # cap bbox scanning for huge bare files


def human(n):
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024 or unit == "GB":
            return f"{n:.0f}{unit}" if unit == "B" else f"{n:.1f}{unit}"
        n /= 1024.0


def try_pyogrio(path):
    try:
        import pyogrio
    except Exception:
        return None
    try:
        info = pyogrio.read_info(path)
    except Exception as exc:  # noqa: BLE001
        return {"notes": [f"pyogrio: {type(exc).__name__}: {exc}"]}
    out: dict = {"engine": "pyogrio"}
    if info.get("features") is not None:
        out["rows"] = int(info["features"])
    if info.get("total_bounds") is not None:
        out["bbox"] = [round(float(v), 6) for v in info["total_bounds"]]
    crs = info.get("crs")
    if crs:
        out["crs"] = str(crs)
    fields = info.get("fields")
    if fields is not None:
        out["fields"] = [str(f) for f in fields]
    gt = info.get("geometry_type")
    if gt:
        out["geometry"] = [str(gt)]
    return out


def bbox_of_coords(coords, acc, depth=0):
    """Walk arbitrarily nested GeoJSON coordinate arrays without allocs."""
    if depth > 6:
        return
    if (
        len(coords) >= 2
        and isinstance(coords[0], (int, float))
        and isinstance(coords[1], (int, float))
    ):
        x, y = float(coords[0]), float(coords[1])
        if acc[0] is None:
            acc[:] = [x, y, x, y]
        else:
            acc[0] = min(acc[0], x)
            acc[1] = min(acc[1], y)
            acc[2] = max(acc[2], x)
            acc[3] = max(acc[3], y)
        return
    for c in coords:
        bbox_of_coords(c, acc, depth + 1)


def from_geojson(path, size):
    out: dict = {"format": "geojson"}
    if size > MAX_FULL_PARSE:
        out["notes"] = [
            f"{human(size)} is over the {human(MAX_FULL_PARSE)} "
            "full-parse cap; showing type only"
        ]
        return out
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            doc = json.load(fh)
    except Exception as exc:  # noqa: BLE001
        out["notes"] = [f"not valid JSON: {type(exc).__name__}"]
        return out
    if isinstance(doc, dict) and doc.get("type") == "FeatureCollection":
        feats = doc.get("features") or []
        out["rows"] = len(feats)
        geoms = {
            f.get("geometry", {}).get("type")
            for f in feats
            if isinstance(f, dict) and f.get("geometry")
        }
        if geoms:
            out["geometry"] = sorted(g for g in geoms if g)
        props = feats[0].get("properties") if feats else None
        if isinstance(props, dict):
            out["fields"] = list(props.keys())
        acc = [None]
        for f in feats[:SAMPLE_COORDS]:
            g = (f or {}).get("geometry") or {}
            if g.get("coordinates"):
                bbox_of_coords(g["coordinates"], acc)
        if acc[0] is not None:
            out["bbox"] = [round(v, 6) for v in acc]
        if len(feats) > SAMPLE_COORDS:
            out.setdefault("notes", []).append(
                f"bbox from first {SAMPLE_COORDS} features"
            )
        # GeoJSON is WGS84 by spec (RFC 7946)
        out["crs"] = "OGC:CRS84"
    elif isinstance(doc, dict):
        out["format"] = "json"
        out["notes"] = [f"JSON, not a FeatureCollection (type={doc.get('type')})"]
    return out


def from_csv(path):
    import csv

    out: dict = {"format": "csv"}
    try:
        with open(path, "r", encoding="utf-8", errors="replace", newline="") as fh:
            rd = csv.reader(fh)
            header = next(rd, None)
            if header is None:
                out["notes"] = ["empty file"]
                return out
            out["fields"] = header
            out["rows"] = sum(1 for _ in rd)
    except Exception as exc:  # noqa: BLE001
        out["notes"] = [f"{type(exc).__name__}: {exc}"]
        return out
    low = [h.strip().lower() for h in out.get("fields", [])]
    for lat in ("lat", "latitude", "y"):
        if lat in low:
            out["notes"] = [f"latitude column: {out['fields'][low.index(lat)]}"]
            break
    for lon in ("lon", "lng", "long", "longitude", "x"):
        if lon in low:
            out.setdefault("notes", []).append(
                f"longitude column: {out['fields'][low.index(lon)]}"
            )
            break
    return out


def from_xml(path, fmt):
    import xml.etree.ElementTree as ET

    out: dict = {"format": fmt}
    try:
        tree = ET.parse(path)
    except Exception as exc:  # noqa: BLE001
        out["notes"] = [f"{type(exc).__name__}: {exc}"]
        return out
    root = tree.getroot()

    def local(tag):
        return tag.rsplit("}", 1)[-1].lower()

    if fmt == "kml":
        placemarks = [e for e in root.iter() if local(e.tag) == "placemark"]
        out["rows"] = len(placemarks)
        geoms = []
        for p in placemarks:
            for e in p.iter():
                lt = local(e.tag)
                if lt in ("point", "linestring", "polygon", "multigeometry"):
                    geoms.append(lt.capitalize())
                    break
        if geoms:
            out["geometry"] = sorted(set(geoms))
    else:  # gpx
        pts = sum(1 for e in root.iter() if local(e.tag) in ("trkpt", "wpt", "rtept"))
        out["rows"] = pts
        out["geometry"] = ["Point"]

    acc = [None]
    for e in root.iter():
        if local(e.tag) == "coordinates":
            for chunk in (e.text or "").split():
                bits = chunk.split(",")
                if len(bits) >= 2:
                    try:
                        bbox_of_coords([float(bits[0]), float(bits[1])], acc)
                    except ValueError:
                        continue
        elif local(e.tag) in ("trkpt", "wpt", "rtept"):
            try:
                bbox_of_coords([float(e.get("lon")), float(e.get("lat"))], acc)
            except (TypeError, ValueError):
                continue
    if acc[0] is not None:
        out["bbox"] = [round(v, 6) for v in acc]
    return out


def main():
    if len(sys.argv) != 2:
        print(json.dumps({"notes": ["usage: info.py FILE"]}))
        return 1
    path = sys.argv[1]
    try:
        size = os.path.getsize(path)
    except OSError as exc:
        print(json.dumps({"notes": [f"cannot stat: {exc.strerror}"]}))
        return 0

    ext = os.path.splitext(path)[1].lower().lstrip(".")
    out: dict = {"bytes": size, "format": ext or "unknown"}

    via = try_pyogrio(path)
    if via is not None:
        out.update(via)
        if not via.get("format"):
            out["format"] = ext or "vector"
    elif ext == "geojson":
        out.update(from_geojson(path, size))
    elif ext == "csv":
        out.update(from_csv(path))
    elif ext in ("kml", "gpx"):
        out.update(from_xml(path, ext))
    elif ext == "topojson":
        out["notes"] = [
            "topojson: install pyogrio for object counts "
            "(bare JSON has no feature list)"
        ]
    elif ext == "kmz":
        out["notes"] = ["kmz is a zip; install pyogrio to read it"]
    else:
        out["notes"] = ["unrecognised extension; showing size only"]
    out.setdefault("engine", "stdlib")

    print(json.dumps(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
