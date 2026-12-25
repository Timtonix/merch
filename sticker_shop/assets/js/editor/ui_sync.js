import {
  BOLDNESS_LABELS,
  FORMAT_PRICES_CENTS,
  customPriceCents,
  formatCmDim,
  formatEuros,
} from "./draft_store";

export function applyInputsFromState() {
  const s = this.state;
  if (this.topInput) this.topInput.value = s.topText;
  if (this.bottomInput) this.bottomInput.value = s.bottomText;
  if (this.fontSizeInput) this.fontSizeInput.value = String(s.fontSize);
  if (this.letterSpacingInput) this.letterSpacingInput.value = String(s.letterSpacing);
  if (this.boldnessInput) this.boldnessInput.value = String(s.textBoldness);
  if (this.outlineWidthInput) this.outlineWidthInput.value = String(s.textOutlineWidth);
  if (this.outlineColorPicker) this.outlineColorPicker.value = s.textOutlineColor;
  if (this.cutoutCleanupInput) this.cutoutCleanupInput.value = String(s.cutoutCleanup);
  if (this.dropDistanceInput) this.dropDistanceInput.value = String(s.dropDistance);
}

export function syncUi() {
  const s = this.state;
  const hasPhoto = Boolean(s.originalDataUrl);

  if (this.fontSizeLabel) this.fontSizeLabel.textContent = `${s.fontSize} px`;
  if (this.letterSpacingLabel) this.letterSpacingLabel.textContent = `${s.letterSpacing}`;
  if (this.boldnessInput) this.boldnessInput.value = String(s.textBoldness);
  if (this.boldnessLabel) {
    this.boldnessLabel.textContent = BOLDNESS_LABELS[s.textBoldness] || "Normal";
  }
  if (this.stage) {
    this.stage.classList.toggle("cursor-pointer", !hasPhoto);
    this.stage.classList.toggle("cursor-grab", hasPhoto);
  }
  if (this.stageLoader) {
    const busy = s.busyBgRemoval || s.busyUpload;
    this.stageLoader.classList.toggle("hidden", !busy);
    this.stageLoader.classList.toggle("flex", busy);
  }
  if (this.zoomRange) this.zoomRange.value = s.zoom.toFixed(2);
  if (this.zoomLabel) this.zoomLabel.textContent = `${Math.round(s.zoom * 100)}%`;
  if (this.cutoutCleanupLabel) this.cutoutCleanupLabel.textContent = String(s.cutoutCleanup);
  if (this.dropDistanceLabel) this.dropDistanceLabel.textContent = `${s.dropDistance} px`;
  if (this.qtyValueEl) this.qtyValueEl.textContent = String(s.quantity);

  if (this.removeBgBtn) {
    this.removeBgBtn.disabled = !hasPhoto || s.busyBgRemoval || s.busyUpload || s.submitting;
  }

  if (this.restoreBgBtn) {
    this.restoreBgBtn.classList.toggle("hidden", !s.bgRemoved);
  }

  if (this.cutoutControls) {
    this.cutoutControls.classList.toggle("hidden", !s.bgRemoved);
  }

  if (this.dropShadowSection) {
    this.dropShadowSection.classList.toggle("hidden", !hasPhoto);
  }

  if (this.bgColorSection) {
    this.bgColorSection.classList.toggle("hidden", !hasPhoto);
  }

  this.el.querySelectorAll("button[data-fit-mode]").forEach((btn) => {
    const active = s.fitMode === btn.dataset.fitMode;
    btn.disabled = !hasPhoto;
    btn.setAttribute("aria-pressed", String(active));
    btn.classList.toggle("border-zinc-900", active);
    btn.classList.toggle("bg-zinc-900", active);
    btn.classList.toggle("text-white", active);
    btn.classList.toggle("dark:border-white", active);
    btn.classList.toggle("dark:bg-white", active);
    btn.classList.toggle("dark:text-zinc-900", active);
    btn.classList.toggle("border-zinc-200", !active);
    btn.classList.toggle("bg-white", !active);
    btn.classList.toggle("text-zinc-700", !active);
    btn.classList.toggle("hover:bg-zinc-100", !active);
    btn.classList.toggle("dark:border-zinc-700", !active);
    btn.classList.toggle("dark:bg-zinc-900", !active);
    btn.classList.toggle("dark:text-zinc-200", !active);
  });

  if (this.bgColorPicker) {
    this.bgColorPicker.value = s.innerBgColor;
  }

  if (this.bwToggleBtn) {
    this.bwToggleBtn.disabled = !hasPhoto;
    this.bwToggleBtn.setAttribute("aria-pressed", String(s.bwFilter));
    this.bwToggleBtn.classList.toggle("border-zinc-900", s.bwFilter);
    this.bwToggleBtn.classList.toggle("bg-zinc-900", s.bwFilter);
    this.bwToggleBtn.classList.toggle("text-white", s.bwFilter);
    this.bwToggleBtn.classList.toggle("border-zinc-200", !s.bwFilter);
    this.bwToggleBtn.classList.toggle("bg-white", !s.bwFilter);
    this.bwToggleBtn.classList.toggle("text-zinc-700", !s.bwFilter);
  }

  if (this.dropShadowToggleBtn) {
    this.dropShadowToggleBtn.disabled = !hasPhoto;
    this.dropShadowToggleBtn.setAttribute("aria-pressed", String(s.dropShadowEnabled));
    this.dropShadowToggleBtn.classList.toggle("border-rose-600", s.dropShadowEnabled);
    this.dropShadowToggleBtn.classList.toggle("bg-rose-600", s.dropShadowEnabled);
    this.dropShadowToggleBtn.classList.toggle("text-white", s.dropShadowEnabled);
    this.dropShadowToggleBtn.classList.toggle("border-zinc-200", !s.dropShadowEnabled);
    this.dropShadowToggleBtn.classList.toggle("bg-white", !s.dropShadowEnabled);
    this.dropShadowToggleBtn.classList.toggle("text-zinc-700", !s.dropShadowEnabled);
  }

  if (this.dropShadowOptions) {
    this.dropShadowOptions.classList.toggle("hidden", !(hasPhoto && s.dropShadowEnabled));
  }

  if (this.dropShadowColorPicker) {
    this.dropShadowColorPicker.value = s.dropShadowColor;
  }

  this.el.querySelectorAll("button[data-drop-swatch]").forEach((btn) => {
    const active = s.dropShadowColor.toLowerCase() === btn.dataset.dropSwatch.toLowerCase();
    btn.classList.toggle("ring-2", active);
    btn.classList.toggle("ring-zinc-900", active);
    btn.classList.toggle("ring-offset-2", active);
  });

  this.el.querySelectorAll("button[data-drop-dir]").forEach((btn) => {
    const active = s.dropDir === btn.dataset.dropDir;
    btn.classList.toggle("border-zinc-900", active);
    btn.classList.toggle("bg-zinc-900", active);
    btn.classList.toggle("text-white", active);
    btn.classList.toggle("border-zinc-200", !active);
    btn.classList.toggle("bg-white", !active);
    btn.classList.toggle("text-zinc-600", !active);
  });

  this.el.querySelectorAll("button[data-bg-swatch]").forEach((btn) => {
    const active = s.innerBgColor.toLowerCase() === btn.dataset.bgSwatch.toLowerCase();
    btn.classList.toggle("ring-2", active);
    btn.classList.toggle("ring-zinc-900", active);
    btn.classList.toggle("ring-offset-2", active);
  });

  if (this.connectionBanner) {
    const showConn = s.offline || s.socketDisconnected;
    this.connectionBanner.classList.toggle("hidden", !showConn);
    this.connectionBanner.classList.toggle("flex", showConn);
  }

  const outlineActive = s.textStyle === "outline" || s.textStyle === "outline_rainbow";
  if (this.outlineOptions) {
    this.outlineOptions.classList.toggle("hidden", !outlineActive);
  }
  if (this.outlineColorPicker) {
    this.outlineColorPicker.value = s.textOutlineColor;
  }
  if (this.outlineWidthLabel) {
    this.outlineWidthLabel.textContent = `${s.textOutlineWidth} px`;
  }
  if (this.outlineRainbowBtn) {
    const isRainbowOutline = s.textStyle === "outline_rainbow";
    this.outlineRainbowBtn.classList.toggle("ring-2", isRainbowOutline);
    this.outlineRainbowBtn.classList.toggle("ring-zinc-900", isRainbowOutline);
    this.outlineRainbowBtn.classList.toggle("ring-offset-2", isRainbowOutline);
  }
  this.el.querySelectorAll("button[data-outline-swatch]").forEach((btn) => {
    const active =
      s.textStyle === "outline" &&
      s.textOutlineColor.toLowerCase() === btn.dataset.outlineSwatch.toLowerCase();
    btn.classList.toggle("ring-2", active);
    btn.classList.toggle("ring-zinc-900", active);
    btn.classList.toggle("ring-offset-2", active);
  });

  this.el.querySelectorAll("button[data-text-style]").forEach((btn) => {
    const targetStyle = btn.dataset.textStyle;
    const active =
      targetStyle === "outline" ? outlineActive : s.textStyle === targetStyle;
    btn.classList.toggle("border-zinc-900", active);
    btn.classList.toggle("bg-zinc-900", active);
    btn.classList.toggle("text-white", active);
    btn.classList.toggle("dark:border-white", active);
    btn.classList.toggle("dark:bg-white", active);
    btn.classList.toggle("dark:text-zinc-900", active);
    btn.classList.toggle("border-zinc-200", !active);
    btn.classList.toggle("bg-zinc-50/90", !active);
    btn.classList.toggle("text-zinc-700", !active);
  });

  this.el.querySelectorAll("button[data-custom-format]").forEach((btn) => {
    const active = s.format === btn.dataset.customFormat;
    btn.classList.toggle("border-zinc-900", active);
    btn.classList.toggle("bg-zinc-900", active);
    btn.classList.toggle("text-white", active);
    btn.classList.toggle("dark:border-white", active);
    btn.classList.toggle("dark:bg-white", active);
    btn.classList.toggle("dark:text-zinc-900", active);
    btn.classList.toggle("border-zinc-200", !active);
    btn.classList.toggle("bg-zinc-50/90", !active);
    btn.classList.toggle("text-zinc-700", !active);
  });

  if (this.customSizePanel) {
    this.customSizePanel.classList.toggle("hidden", s.format !== "custom");
  }
  if (this.customSizeRange) {
    this.customSizeRange.value = String(s.customSizeMm);
  }
  const customDim = `${formatCmDim(s.customSizeMm)}×${formatCmDim(s.customSizeMm)} cm`;
  const customCents = customPriceCents(s.customSizeMm);
  if (this.customSizeLabel) this.customSizeLabel.textContent = customDim;
  if (this.customSizePrice) this.customSizePrice.textContent = formatEuros(customCents);

  const customBtnSub = this.el.querySelector("#custom-format-custom-subtitle");
  if (customBtnSub) {
    customBtnSub.textContent = `${customDim} · ${formatEuros(customCents)}`;
  }

  if (this.addToCartBtn) {
    const unitCents = s.format === "custom" ? customCents : FORMAT_PRICES_CENTS[s.format] || 20;
    const totalCents = unitCents * s.quantity;
    this.addToCartBtn.disabled = !hasPhoto || s.busyBgRemoval || s.busyUpload || s.submitting;
    const labelSpan = this.addToCartBtn.querySelector("[data-submit-label]");
    if (labelSpan) {
      labelSpan.textContent = s.submitting
        ? "Génération HD 300 DPI..."
        : `Créer & ajouter au panier (${formatEuros(totalCents)})`;
    }
  }

  if (this.downloadPngBtn) {
    this.downloadPngBtn.disabled = !hasPhoto || s.busyBgRemoval || s.busyUpload || s.busyDownload;
    const dlLabel = this.downloadPngBtn.querySelector("[data-download-label]");
    if (dlLabel) {
      dlLabel.textContent = s.busyDownload ? "Export PNG HD..." : "Télécharger en PNG (HD)";
    }
  }
}

export function showError(msg) {
  if (!this.errorBox) return;
  if (msg) {
    this.errorBox.textContent = msg;
    this.errorBox.classList.remove("hidden");
  } else {
    this.errorBox.textContent = "";
    this.errorBox.classList.add("hidden");
  }
}
