import { RAINBOW_PALETTE, DROP_DIRECTIONS, clamp } from "./draft_store";

export const SVG_NS = "http://www.w3.org/2000/svg";
export const XLINK_NS = "http://www.w3.org/1999/xlink";
export const FONT_FAMILY =
  "'StickerFuturaBlack', 'Jost* Black', 'Jost* Bold', 'Jost*', Futura, 'DejaVu Sans', sans-serif";

export function charAdvanceEm(ch) {
  if (ch === " ") return 0.45;
  if ("IÎÏÍil1.,'’!:;|".includes(ch)) return 0.38;
  if ("JLFTEPS-/".includes(ch)) return 0.64;
  if ("MWŒÆ@%".includes(ch)) return 0.94;
  if (ch === ch.toLowerCase() && ch !== ch.toUpperCase()) return 0.62;
  return 0.76;
}

export function computeDropOffsets() {
  const [dxDir, dyDir] = DROP_DIRECTIONS[this.state.dropDir] || DROP_DIRECTIONS.ne;
  const dist = clamp(this.state.dropDistance, 6, 36);
  return {
    dx: Math.round(dxDir * dist * 0.85),
    dy: Math.round(dyDir * dist * 0.55),
  };
}

export function buildSvgDom() {
  if (!this.stage) return;
  this.stage.innerHTML = "";

  const svg = document.createElementNS(SVG_NS, "svg");
  svg.setAttribute("viewBox", "0 0 1000 1000");
  svg.setAttribute("class", "w-full h-full drop-shadow-xl select-none");

  const defs = document.createElementNS(SVG_NS, "defs");

  const clip = document.createElementNS(SVG_NS, "clipPath");
  clip.setAttribute("id", "preview-inner-circle-clip");
  const clipCircle = document.createElementNS(SVG_NS, "circle");
  clipCircle.setAttribute("cx", "500");
  clipCircle.setAttribute("cy", "500");
  clipCircle.setAttribute("r", "390");
  clip.appendChild(clipCircle);
  defs.appendChild(clip);

  this.subjectFilterEl = document.createElementNS(SVG_NS, "filter");
  this.subjectFilterEl.setAttribute("id", "preview-subject-fx");
  this.subjectFilterEl.setAttribute("filterUnits", "userSpaceOnUse");
  this.subjectFilterEl.setAttribute("x", "80");
  this.subjectFilterEl.setAttribute("y", "80");
  this.subjectFilterEl.setAttribute("width", "840");
  this.subjectFilterEl.setAttribute("height", "840");
  this.subjectFilterEl.setAttribute("color-interpolation-filters", "sRGB");
  defs.appendChild(this.subjectFilterEl);

  this.topArcPath = document.createElementNS(SVG_NS, "path");
  this.topArcPath.setAttribute("id", "preview-top-text-arc");
  defs.appendChild(this.topArcPath);

  this.bottomArcPath = document.createElementNS(SVG_NS, "path");
  this.bottomArcPath.setAttribute("id", "preview-bottom-text-arc");
  defs.appendChild(this.bottomArcPath);

  svg.appendChild(defs);

  const outerCircle = document.createElementNS(SVG_NS, "circle");
  outerCircle.setAttribute("cx", "500");
  outerCircle.setAttribute("cy", "500");
  outerCircle.setAttribute("r", "499");
  outerCircle.setAttribute("fill", "#000000");
  svg.appendChild(outerCircle);

  this.innerBgCircle = document.createElementNS(SVG_NS, "circle");
  this.innerBgCircle.setAttribute("cx", "500");
  this.innerBgCircle.setAttribute("cy", "500");
  this.innerBgCircle.setAttribute("r", "390");
  this.innerBgCircle.setAttribute("fill", "#ffffff");
  svg.appendChild(this.innerBgCircle);

  const clipGroup = document.createElementNS(SVG_NS, "g");
  clipGroup.setAttribute("clip-path", "url(#preview-inner-circle-clip)");

  this.fxGroup = document.createElementNS(SVG_NS, "g");
  this.imageEl = document.createElementNS(SVG_NS, "image");
  this.imageEl.setAttribute("x", "110");
  this.imageEl.setAttribute("y", "110");
  this.imageEl.setAttribute("width", "780");
  this.imageEl.setAttribute("height", "780");
  this.imageEl.setAttribute("visibility", "hidden");
  this.fxGroup.appendChild(this.imageEl);
  clipGroup.appendChild(this.fxGroup);

  const placeholderText = document.createElementNS(SVG_NS, "text");
  placeholderText.setAttribute("x", "500");
  placeholderText.setAttribute("y", "510");
  placeholderText.setAttribute("text-anchor", "middle");
  placeholderText.setAttribute("fill", "#71717a");
  placeholderText.setAttribute("font-size", "42");
  placeholderText.setAttribute("font-weight", "700");
  placeholderText.setAttribute("font-family", "DejaVu Sans, Arial, sans-serif");
  placeholderText.textContent = "Ajoute ta photo";

  this.placeholderGroup = document.createElementNS(SVG_NS, "g");
  this.placeholderGroup.appendChild(placeholderText);
  clipGroup.appendChild(this.placeholderGroup);

  svg.appendChild(clipGroup);

  const innerRim = document.createElementNS(SVG_NS, "circle");
  innerRim.setAttribute("cx", "500");
  innerRim.setAttribute("cy", "500");
  innerRim.setAttribute("r", "390");
  innerRim.setAttribute("fill", "none");
  innerRim.setAttribute("stroke", "#000000");
  innerRim.setAttribute("stroke-width", "5");
  svg.appendChild(innerRim);

  this.textLayer = document.createElementNS(SVG_NS, "g");
  svg.appendChild(this.textLayer);

  this.svg = svg;
  this.stage.appendChild(svg);
}

export function updateSubjectFilter() {
  if (!this.subjectFilterEl || !this.fxGroup) return;
  const s = this.state;
  const applyDrop = s.dropShadowEnabled;
  const applyBw = s.bwFilter;

  this.subjectFilterEl.innerHTML = "";

  if (!applyDrop && !applyBw) {
    this.fxGroup.removeAttribute("filter");
    return;
  }

  let sourceForMerge = "SourceGraphic";

  if (applyBw) {
    const bw = document.createElementNS(SVG_NS, "feColorMatrix");
    bw.setAttribute("in", "SourceGraphic");
    bw.setAttribute("type", "saturate");
    bw.setAttribute("values", "0");
    bw.setAttribute("result", "bwImg");
    this.subjectFilterEl.appendChild(bw);
    sourceForMerge = "bwImg";
  }

  if (applyDrop) {
    const { dx, dy } = this.computeDropOffsets();
    const flood = document.createElementNS(SVG_NS, "feFlood");
    flood.setAttribute("flood-color", s.dropShadowColor);
    flood.setAttribute("flood-opacity", "1");
    flood.setAttribute("result", "shadowColor");

    const comp = document.createElementNS(SVG_NS, "feComposite");
    comp.setAttribute("in", "shadowColor");
    comp.setAttribute("in2", "SourceAlpha");
    comp.setAttribute("operator", "in");
    comp.setAttribute("result", "silhouette");

    const offset = document.createElementNS(SVG_NS, "feOffset");
    offset.setAttribute("in", "silhouette");
    offset.setAttribute("dx", String(dx));
    offset.setAttribute("dy", String(dy));
    offset.setAttribute("result", "offsetShadow");

    const merge = document.createElementNS(SVG_NS, "feMerge");
    const n1 = document.createElementNS(SVG_NS, "feMergeNode");
    n1.setAttribute("in", "offsetShadow");
    const n2 = document.createElementNS(SVG_NS, "feMergeNode");
    n2.setAttribute("in", sourceForMerge);
    merge.appendChild(n1);
    merge.appendChild(n2);

    this.subjectFilterEl.appendChild(flood);
    this.subjectFilterEl.appendChild(comp);
    this.subjectFilterEl.appendChild(offset);
    this.subjectFilterEl.appendChild(merge);
  }

  this.fxGroup.setAttribute("filter", "url(#preview-subject-fx)");
}

const CIRCLE_DIAMETER = 780.0;
const CONTAIN_INNER_DIAMETER = 770.0;

export function computeImageBox(imgW, imgH, fitMode, bgRemoved) {
  const w = typeof imgW === "number" && imgW > 0 ? imgW : 1.0;
  const h = typeof imgH === "number" && imgH > 0 ? imgH : 1.0;

  let scale;
  if (fitMode === "contain" && bgRemoved) {
    scale = CIRCLE_DIAMETER / Math.max(w, h);
  } else if (fitMode === "contain") {
    scale = CONTAIN_INNER_DIAMETER / Math.hypot(w, h);
  } else {
    scale = CIRCLE_DIAMETER / Math.min(w, h);
  }

  const boxW = w * scale;
  const boxH = h * scale;
  return {
    x: 500.0 - boxW / 2.0,
    y: 500.0 - boxH / 2.0,
    width: boxW,
    height: boxH,
  };
}

export function renderSvg() {
  if (!this.stage) return;
  const s = this.state;

  const activeDataUrl = s.bgRemoved && s.cutoutDataUrl ? s.cutoutDataUrl : s.originalDataUrl;
  const innerFill = s.innerBgColor || "#ffffff";
  this.innerBgCircle.setAttribute("fill", innerFill);
  this.updateSubjectFilter();

  if (activeDataUrl) {
    const [activeW, activeH] =
      s.bgRemoved && s.cutoutDataUrl
        ? [s.cutoutWidth, s.cutoutHeight]
        : [s.originalWidth, s.originalHeight];
    const fitMode = s.fitMode === "contain" || s.fitMode === "cover" ? s.fitMode : "cover";
    const box = computeImageBox(activeW, activeH, fitMode, s.bgRemoved);

    this.imageEl.setAttribute("x", box.x.toFixed(2));
    this.imageEl.setAttribute("y", box.y.toFixed(2));
    this.imageEl.setAttribute("width", box.width.toFixed(2));
    this.imageEl.setAttribute("height", box.height.toFixed(2));
    this.imageEl.setAttribute("href", activeDataUrl);
    this.imageEl.setAttributeNS(XLINK_NS, "xlink:href", activeDataUrl);
    this.imageEl.setAttribute("preserveAspectRatio", "xMidYMid meet");
    this.imageEl.setAttribute(
      "transform",
      `translate(${s.offsetX.toFixed(2)} ${s.offsetY.toFixed(2)}) translate(500 500) scale(${s.zoom.toFixed(3)}) translate(-500 -500)`
    );
    this.imageEl.setAttribute("visibility", "visible");
    this.placeholderGroup.setAttribute("visibility", "hidden");
  } else {
    this.imageEl.setAttribute("visibility", "hidden");
    this.placeholderGroup.setAttribute("visibility", "visible");
  }

  this.textLayer.innerHTML = "";
  this.appendCurvedText(
    s.topText.trim(),
    "top",
    s.textStyle,
    s.fontSize,
    s.letterSpacing,
    s.textBoldness,
    s.textOutlineColor,
    s.textOutlineWidth
  );
  this.appendCurvedText(
    s.bottomText.trim(),
    "bottom",
    s.textStyle,
    s.fontSize,
    s.letterSpacing,
    s.textBoldness,
    s.textOutlineColor,
    s.textOutlineWidth
  );
}

export function appendCurvedText(
  text,
  position,
  style,
  fontSize,
  letterSpacing,
  boldness = 1,
  outlineColor = "#ef4444",
  outlineWidth = 8
) {
  if (!text) return;

  const graphemes = Array.from(text);
  const widths = graphemes.map((ch) => charAdvanceEm(ch) * fontSize);
  const gap = fontSize * (letterSpacing / 1000.0);
  const totalLen =
    widths.reduce((acc, w) => acc + w, 0) + gap * Math.max(0, graphemes.length - 1);
  const radius = 445.0;
  const totalAngle = totalLen / radius;
  const fontWeight = boldness === 0 ? "700" : "900";
  const boldStrokeNum = fontSize * Math.max(0, boldness - 1) * 0.01;
  const boldStroke = boldStrokeNum.toFixed(2);
  const hasOutline = style === "outline" || style === "outline_rainbow";

  const startAngle =
    position === "top" ? -Math.PI / 2 - totalAngle / 2 : Math.PI / 2 + totalAngle / 2;

  let dist = 0;
  let colorIdx = 0;

  for (let i = 0; i < graphemes.length; i++) {
    const ch = graphemes[i];
    const w = widths[i];
    const centerDist = dist + w / 2;
    dist += w + gap;

    if (ch.trim() === "") continue;

    const theta =
      position === "top" ? startAngle + centerDist / radius : startAngle - centerDist / radius;
    const rotDeg =
      position === "top" ? (theta * 180) / Math.PI + 90 : (theta * 180) / Math.PI - 90;

    const x = (500 + radius * Math.cos(theta)).toFixed(2);
    const y = (500 + radius * Math.sin(theta)).toFixed(2);
    const rotAttr = `rotate(${rotDeg.toFixed(2)} ${x} ${y})`;

    if (hasOutline) {
      const strokeColor =
        style === "outline_rainbow"
          ? RAINBOW_PALETTE[colorIdx % RAINBOW_PALETTE.length]
          : outlineColor;
      const outerStroke = (boldStrokeNum + 2 * outlineWidth).toFixed(2);

      const outlineNode = document.createElementNS(SVG_NS, "text");
      outlineNode.setAttribute("x", x);
      outlineNode.setAttribute("y", y);
      outlineNode.setAttribute("dy", "0.35em");
      outlineNode.setAttribute("transform", rotAttr);
      outlineNode.setAttribute("font-family", FONT_FAMILY);
      outlineNode.setAttribute("font-weight", fontWeight);
      outlineNode.setAttribute("font-size", String(fontSize));
      outlineNode.setAttribute("text-anchor", "middle");
      outlineNode.setAttribute("fill", "none");
      outlineNode.setAttribute("stroke", strokeColor);
      outlineNode.setAttribute("stroke-width", outerStroke);
      outlineNode.setAttribute("stroke-linejoin", "round");
      outlineNode.setAttribute("stroke-linecap", "round");
      outlineNode.textContent = ch;
      this.textLayer.appendChild(outlineNode);
    }

    const color =
      style === "rainbow"
        ? RAINBOW_PALETTE[colorIdx % RAINBOW_PALETTE.length]
        : "#ffffff";
    colorIdx++;

    const t = document.createElementNS(SVG_NS, "text");
    t.setAttribute("x", x);
    t.setAttribute("y", y);
    t.setAttribute("dy", "0.35em");
    t.setAttribute("transform", rotAttr);
    t.setAttribute("font-family", FONT_FAMILY);
    t.setAttribute("font-weight", fontWeight);
    t.setAttribute("font-size", String(fontSize));
    t.setAttribute("text-anchor", "middle");
    t.setAttribute("fill", color);
    if (boldness >= 2) {
      t.setAttribute("stroke", color);
      t.setAttribute("stroke-width", boldStroke);
      t.setAttribute("stroke-linejoin", "round");
      t.setAttribute("stroke-linecap", "round");
    } else {
      t.setAttribute("stroke", "none");
    }
    t.textContent = ch;
    this.textLayer.appendChild(t);
  }
}
