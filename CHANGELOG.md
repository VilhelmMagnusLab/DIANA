# My Pipeline: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.0.20] - 2026-12-11

**Main changes since v1.0.19:**
1. ClairS-TO failures now stop the pipeline with an error instead of producing placeholder VCFs that looked like "no somatic variants".
2. New containers: Sniffles 2.8.1 (`sniffles281`) and modkit 0.6.4 (`modkit:0.6.4`), which fixes the 0% methylation seen when modkit 0.3.3 estimated a pass threshold of 1.
3. New per-sample SNV panel and hotspot coverage tables in `routine_annotation/<sample>/coverage/`, plus a versioned SNV panel gene list in `assets/snv_panel/`.
4. TERT C250T is now labelled `Likely_pathogenic` (was `Benign`) in the TERTp track.

### `Changed`
- Sniffles2 container: `snifflesv252_update` (Sniffles 2.5.2) replaced by `vilhelmmagnuslab/sniffles281` (Sniffles 2.8.1, `sniffles281_latest.sif`).
- Modkit container: `modkit_latest.sif` (modkit 0.3.3) replaced by `vilhelmmagnuslab/modkit:0.6.4` (`modkit_0.6.4.sif`). modkit 0.6.4 no longer estimates a pass threshold of 1 for C (see Fixed below); `--modified-bases 5mC 5hmC` is added automatically.
- Dockerfiles for the new images: `dockerfiles/Dockerfilesniffles281` and `dockerfiles/Dockerfilemodkit064`.
- Setup scripts (`setup_pipeline.sh`, `setup_singularity.sh`, `setup_docker.sh`) accept a pinned tag (`image:tag`, saved as `<name>_<tag>.sif`); images without a tag still pull `latest`.

### `Added`
- SNV panel coverage (new process `snv_panel_coverage`, script `bin/snv_panel_coverage.sh`, igv_report container). For each sample, from the ROI BAM used for SNV calling:
  - `<sample>_snv_panel_coverage.tsv`: mean depth and % of bases at >= `snv_depth_threshold` for every panel region (whole gene spans).
  - `<sample>_snv_hotspot_coverage.tsv`: minimum depth at 11 hotspots (IDH1 R132, IDH2 R140/R172, TERT C228T/C250T, H3-3A K27/G34, H3C2 K27, BRAF V600, PIK3CA E545/H1047), with positions checked against the GRCh38 reference.
  - Both are published to `routine_annotation/<sample>/coverage/`.
- The coverage tables are additional outputs only; they are not shown in the PDF report.
- `assets/snv_panel/snv_panel_genes.tsv`: versioned, human-readable list of the SNV calling panel (gene, coordinates, strand, Ensembl ID, RefSeq transcript), generated from `roi.protein_coding.bed`. `assets/snv_panel/snv_hotspots.bed`: the hotspot list (`params.snv_hotspots_bed`).

### `Fixed`
- `run_clairs_to`: a ClairS-TO failure was hidden (`|| echo ...`) and placeholder VCFs without a `#CHROM` header were written, so a failed run looked like "no somatic variants". The process now stops with an error if ClairS-TO exits non-zero, or if `snv.vcf.gz`/`indel.vcf.gz` is missing, not valid bgzip, or has no `#CHROM` header. It logs the number of records in each VCF and no longer ignores `tabix` errors. A run with no somatic variants is unaffected: ClairS-TO still writes headed, empty VCFs.
- `TERTp_variants.bed`: TERT C250T was labelled `Benign`; it is now `Likely_pathogenic`, like C228T. This label is shown only in the TERTp igv-report track. The SNV table always keeps TERT upstream variants, whatever their ClinVar class. The file now ships in git as `assets/TERTp_variants.bed` (`params.tertp_variants` in `annotation.config`), so a `git pull` delivers it without a new reference download.
- `copy_results_to_summary`: its input channels were combined without matching on sample, so with several samples a summary folder could receive another sample's files. The channels are now joined by `sample_id` (PR #8).
- CNV plot (`bin/CNV_function_new_update.R`):
  - Chromosome names in the calls and in `CNV_genes_tuned.csv` are normalised (no `chr` prefix, text) before they are joined. The join no longer fails when one side is read as integer (autosomes only) and the other as text (with chrX/chrY).
  - Losses are now capped at -2.5 instead of -2, and the y-axis runs from -2.5 to 2.5. Gains are still capped at 2, drawn as triangles above the limit.
- `run_epi2me_modkit`: methylation could read 0% at every CpG without any error. modkit 0.3.3 (in `modkit_latest.sif`) estimates the pass threshold from the first reads of each 1 Mb interval rather than from a random sample, and can estimate 1 for C (seen with a SUP-basecalled cfDNA sample, dorado `sup@v5.2.0`, `5mC_5hmC@v2`). Every 5mC/5hmC call then fails, so the methylation classes and MGMT status are invalid, while CNV, SV and SNV results are not affected. modkit itself handles this case from v0.5.0 ("Fallback to ML 254 when threshold is estimated as 1.0", revised in v0.5.1-rc1) and changed its read sampling in v0.6.2.
  - The process now stops with an error when the modkit log shows a C threshold of 1.
  - Added `params.modkit_filter_threshold` (default `null`: modkit estimates the threshold, as before) to set fixed pass thresholds, e.g. `"C:0.9 A:1"`.
  - Added `params.modkit_bin` (default `modkit`: the one in the modkit container, now `modkit_0.6.4.sif`) to run another modkit binary.
  - `--modified-bases 5mC 5hmC` is added automatically when the modkit in use requires it (>= 0.6).
  - With the defaults, a sample whose threshold is estimated normally gives the same output as before (byte-identical bedMethyl in a test run). With modkit 0.6.4, the whole pipeline ran and gave the same methylation classes and MGMT status as modkit 0.3.3 with the fixed threshold.
  - Troubleshooting entry in README.md.

## [1.0.19] - 2026-09-11

**Main changes since v1.0.18:**
1. Added a user-configurable output directory: `-o`/`--output-dir` on `smart_sample_monitor_v2.sh` and `--output_path` (alias `--path_output`) on `--run_mode_order`, so different sample runs can target different project directories without editing config.
2. Added a BAF plot to `routine_results/{sample_id}/{sample_id}_baf.pdf`, used to help evaluate sample contamination.

### `Added`
- Added roi.bam reuse to standalone `--run_mode_epi2me snv` in `modules/epi2me.nf`: a sample whose `{sample_id}.roi.bam`/`.bai` already exists in `params.roi_bam_folder` now skips `extract_roi` (and the merged-BAM existence requirement) entirely and reuses it directly, instead of unconditionally erroring with `"BAM file or index file not found"` when only the merged BAM is missing
  - Scoped to standalone `snv` mode only — `all` mode still always re-extracts, since it also needs the real merged BAM directly for `modkit`/`cnv`/`sv`/`stat` regardless
  - Implemented via a `.branch{}` split of `input_channel` into `reuse` (existing roi.bam) and `extract` (needs `extract_roi`) subsets, mixed back into `roi_bam_ch`
- Added a `baf_extract` process to `modules/epi2me.nf`, generating a BAF/VAF plot (germline B-allele frequency + somatic variant allele fraction, ROI genes) from ClairS-TO's `snv.vcf.gz`, used to help evaluate sample contamination, published to `routine_results/{sample_id}/{sample_id}_baf.pdf`
  - Added `bin/baf_extract.sh` (`<snv_vcf.gz> <output_dir> <sample_id>`) and `bin/BAF_plot.r` (`<germline_txt> <somatic_txt> <output_pdf> <sample_id>`) — both take explicit file paths rather than assuming a fixed `routine_epi2me/{id}/clairsto_output/`+`routine_results/{id}/` directory layout, so the Nextflow process can pass its staged input directly with no path-reshaping step, and the scripts are reusable standalone against any ClairS-TO VCF
  - Plot titles include the sample ID (e.g. "BAF plot of {sample_id} assumed germline variants in the ROI genes")
  - `BAF_plot.r` handles a sample with zero qualifying germline or somatic SNVs (e.g. an empty `snv.vcf.gz`) without crashing: `1:length(x)` on a 0-row table produces `c(1, 0)` in R rather than an empty sequence, causing a `data.frame` row-count-mismatch error — fixed with `seq_along()`; `plot()`'s auto-computed `xlim` also returns non-finite `Inf`/`-Inf` on 0-row input and crashes `plot.window()` — fixed with an explicit `xlim` fallback. Produces a clean empty plot instead of failing the process
  - Runs right after `run_clairs_to` in its own `snv`-mode block (mirroring `extract_roi`'s style), chained off `run_clairs_to`'s `snv_vcf` emit via a workflow-level `clairsto_snv_vcf_ch`; added to the existing SNV/cramino completion barrier so `run_mode_order`/`run_mode_epiannotation` correctly wait for it before the annotation stage starts
  - Reuses the `annotcnv_images_27feb1025` container (same one `annotatecnv` uses) with its `annotatecnv_env` conda environment activated, for R + standard shell tools
- Added automatic PacBio/ONT platform detection to `run_clair3` and `run_clairs_to` in `modules/epi2me.nf`, so a mix of ONT and PacBio samples can be processed by the same pipeline run without a manual flag
  - Both processes read the input BAM's `@RG PL:` tag via `samtools view -H | grep -oP 'PL:\K[A-Za-z0-9_]+'`
  - `run_clair3`: `PL:PACBIO` switches to `--platform="hifi"` with `--model_path="/opt/models/hifi_revio"`; otherwise unchanged (`--platform="ont"` with the existing `clair3_model_path`/`clair3_model_path_hac` params)
  - `run_clairs_to`: `PL:PACBIO` switches to `--platform="hifi_revio"`; otherwise unchanged (`--platform="ont_r10_dorado_4khz"`)
  - A BAM with no `@RG PL` tag falls back to the ONT path, matching prior behavior
- Added `bin/classify_sv_v5.py`, replacing the multi-script Perl/Python fusion pipeline previously used by `svannasv_fusion_events`
  - Single BEDTools/bcftools-based script: classifies SVs, detects gene fusions, and filters by ROI gene list in one pass
  - New SV-level outputs: `sv_classified.tsv`, `sv_bnd.tsv`, `sv_breakpoints.tsv`, `sv_fusions.tsv`, `sv_fusions_any_any.tsv`, `sv_fusions_any_gbm.tsv`, `sv_fusions_both_gbm.tsv`, `sv_fusions_gbm_protein.tsv`, `sv_gbm_genes.tsv`, `sv_breakpoints_gbm.tsv`
  - Added `extract_sv_info()` — reads `INFO/SUPPORT` and `INFO/AF` (Sniffles2 allele frequency) per SV record and attaches `support`/`af` columns to all fusion outputs
  - Added 5'/3' fusion partner ordering: `gene_A`/`fusion_name` is always the inferred 5' partner, `gene_B` the 3' partner
    - Intrachromosomal (DEL/DUP/INV): retained breakpoint side inferred from SV type (DUP joins the duplicated segment's inside edges; DEL/INV/other join the outside flanks), combined with each gene's strand
    - Translocations (BND): orientation derived from the VCF ALT bracket notation (`t[p[`, `t]p]`, `]p]t`, `[p[t`) rather than just chrom/pos
    - Falls back to original left/right (or own/mate) order when orientation is ambiguous
  - Validated against the canonical `FGFR3::TACC3` duplication fusion
- Added `gbm_protein_fusion_channel` / `gbmproteinfusionout` emit to `svannasv_fusion_events`, threading `sv_fusions_gbm_protein.tsv` through to the markdown report as a new trailing Rscript argument (`args[32]` in the Rmd), separate from the existing `sv_fusions_both_gbm.tsv` (`filterfusioneventout`)
  - Executive Summary fusion table now reads `sv_fusions_both_gbm.tsv` (stricter: both genes in ROI list)
  - Extended Report fusion table now reads `sv_fusions_gbm_protein.tsv` (broader: any ROI gene + protein-coding partner)
- Added `Support`/`VAF`/`Breakpoint A`/`Breakpoint B` columns to both fusion tables in `nextflow_markdown_pipeline_update_final.Rmd`, and embedded the partner gene name into the chromosome columns (e.g. `chrX[BCOR]`)
- Added `--clair3_model sup|hac` parameter to select Clair3/ClairS-TO basecalling model at runtime
  - `sup` (Super Accuracy, default) uses `r1041_e82_400bps_sup_v520`
  - `hac` (High Accuracy) uses `r1041_e82_400bps_hac_v520`
  - Both paths defined in `conf/epi2me.config`; selection resolved in `modules/epi2me.nf` at runtime
  - Default set in `nextflow.config` as `clair3_model = "sup"`
- Updated Clair3 container to PyTorch-based `hkubal/clair3:latest` (conda env `clair3_v2`)
  - Supports newer PyTorch-format model files (`.pt`) required by v520+ models
  - `run_clair3` conda activation now falls back gracefully: `clair3_v2` → `clair3` → continues
- Added timestamped ROI BED file copy to `routine_results/{sample_id}/` for run traceability
  - Filename format: `roi.protein_coding_dd_mm_YYYY_HHmm.bed`
  - Allows tracking which ROI version was used for any given sample run
  - `copy_results_to_summary` now runs for all annotation modes (`run_mode_order`, `run_mode_epiannotation`, `run_mode_annotation`)
- Added Sturgeon classifier as optional — pipeline continues without `general.zip` if absent
  - Warning logged when model not found; all other analyses unaffected
  - README updated with Dropbox download link and note that file must remain as a zip archive
- Added both Capper et al. and pan-cancer (pancan) classifiers running by default in every pipeline run
  - New `crossNN_pancan` process outputs `{sample_id}_nanodx_classifier_pancan.tsv/txt`
  - New `tsne_plot_pancan` process outputs `{sample_id}_tsne_plot_pancan.pdf/html`
  - Pancan files copied to `routine_results/{sample_id}/` alongside Capper files
  - Executive summary shows two classification tables: Pancan first, then Capper et al.
  - Dedicated container mappings added for `crossNN_pancan` and `tsne_plot_pancan` in `conf/annotation.config`
  - Graceful fallback: if pancan tsne fails (e.g. corrupted training set), pipeline continues and report still generates
- Added `setup_vep_cache()` to `setup_pipeline.sh` — automatically downloads Ensembl VEP cache (v115, GRCh38) from Ensembl FTP into `data/humandb/homo_sapiens_refseq/` during installation
  - Download is **non-fatal**: if Ensembl FTP is unreachable the installation continues normally with ANNOVAR as the default annotator
  - Prints manual download instructions when the download fails so users can install the cache later
  - Skips silently if `homo_sapiens_refseq/` already exists
- Added `ensemblorg/ensembl-vep:latest` to `setup_pipeline.sh` container pulls (Docker and Singularity), needed only when `snv_annotator = "vep"`
  - Singularity image is named `ensembl-vep_latest.sif`; updated `conf/annotation.config` (`clair3_annotate_vep`/`clairs_to_annotate_vep`) and `CONTAINERS.md` to match
- Added preprint citation to README (Bope CD et al. 2026, https://doi.org/10.64898/2026.03.25.714119)
- Added `extract_roi` process to `modules/epi2me.nf` — runs for `snv` and `all` modes, directly feeding `run_clair3` and `run_clairs_to` without requiring a separate mergebam step
- Added missing `occ_bam_dir` and `roi_bed` parameters to `conf/epi2me.config`
- Added `extract_roi` container and cpus configuration to `conf/epi2me.config` (Singularity and Docker profiles)
- Added quality caution warnings to executive summary in PDF report
  - Low Tumor Content warning shown when estimated tumor content is ≤15%
  - Low Coverage warning shown when mean sequencing coverage is <30x
  - Both warnings are independent and display simultaneously when both thresholds are missed
  - Warnings use `warning.png` icon staged via Nextflow path and rendered with LaTeX `\includegraphics`
  - Fallback plain-text warning rendered when image is unavailable
- Added PDF printer compatibility improvements
  - `\pdfminorversion=4` in LaTeX header forces PDF 1.4 output (universally printable)
  - Ghostscript post-processing step in `annotation:markdown_report` flattens embedded graphics and fonts
  - Ghostscript step is soft — skips silently if `gs` is not installed on the host, no extra install required

### `Changed`
- Set a separate classification cut-off for the Executive Summary tables in the markdown PDF report: Pan-cancer (pancan) classifier changed from `0.2` to `0.15`; Capper CNS classifier unchanged at `0.2`
  - `render_classification_table()` in `nextflow_markdown_pipeline_update_final.Rmd` gained a `cutoff` parameter (default `0.2`); the pancan call now passes `cutoff = 0.15`
  - Only affects the Executive Summary tables — the Capper-only narrative text and Top-5 score plots further down the report still use the `0.2` line
- Clarified "no fusion event detected" wording in the markdown PDF report so the Executive Summary and Extended Report can't appear to contradict each other
  - Executive Summary (strict, both-in-ROI criteria): now states no fusion was found *under that criterion* and points to the Extended Report for the broader search
  - Extended Report (broader, ROI gene + protein-coding partner criteria): now states no qualifying fusion was found under any of the report's filtering criteria
- Replaced the `svannasv_fusion_events` process's Perl/Python script chain (`create_gff3_with_introns.py`, `breaking_point_bed_translocation_exon.py`, `remove_duplicate_report_exon.py`, `annotate_intergenic_breakpoints.py`, `summarize_fusion_features.py`, `filter_fusion_complete_ensembl.py`) with a single call to `classify_sv_v5.py`
- Bundled ANNOVAR Perl scripts into `bin/` with permission from the ANNOVAR authors
  - Scripts included: `annotate_variation.pl`, `coding_change.pl`, `convert2annovar.pl`, `table_annovar.pl`, `index_annovar.pl`, `prepare_annovar_user.pl`
  - Created `THIRD_PARTY_LICENSES.md` with ANNOVAR licence notice and required citation (Wang et al. 2010, *NAR*)
  - README ANNOVAR section updated: manual copy instructions removed, licence notice and link to `THIRD_PARTY_LICENSES.md` added
- Changed default SNV annotator from `"vep"` to `"annovar"` in `nextflow.config`
  - VEP remains available via `--snv_annotator vep` or by editing `nextflow.config`
  - README annotator table and code examples updated to reflect new default
- Updated Zenodo record from `20609244` to `20761496` (DOI: `10.5281/zenodo.20761496`)
  - Carries the corrected `reference_core.tar.gz` (updated `roi.protein_coding.bed`/`roi_fusions_genes.txt`, plus `Assembly.zip`/`svanna-data.zip` restored after being accidentally dropped in a rebuild)
  - `humandb.tar.gz` and `diana_dummy.tar.gz` unchanged (verified identical checksums to the prior record)
- Updated Zenodo record from `19232427` to `20596458`, then to `20609244` (DOI: `10.5281/zenodo.20609244`)
  - Updated `setup_pipeline.sh` (header comment, `ZENODO_RECORD` variable, summary banner)
  - Updated all DOI links in `README.md`
  - Rebuilt Zenodo archives: `humandb.tar.gz`, `reference_core.tar.gz`, `diana_dummy.tar.gz`
  - `humandb.tar.gz` no longer bundles the VEP cache (`homo_sapiens_refseq/`) — now downloaded directly from Ensembl during setup (see below)
  - `reference_core.tar.gz` rebuilt to additionally bundle `Assembly.zip`, `svanna-data.zip`, and the `r1041_e82_400bps_sup_v520`/`hac_v520` Clair3 models, all automatically extracted by `setup_pipeline.sh`
- Added MD5 checksum verification (`verify_checksum()`, `ARCHIVE_MD5` map) to `setup_pipeline.sh` for all Zenodo archive downloads
  - Detects corrupted/interrupted downloads immediately instead of failing later during extraction
  - On mismatch, deletes the bad file and exits with instructions to re-run the script to retry
- Removed `general.zip` (Sturgeon classifier) and `r1041_e82_400bps_sup_v420.zip` (old Dorado model) from `setup_pipeline.sh` downloads
  - `general.zip` is no longer hosted on Zenodo — users download it manually per the README's Sturgeon section (Dropbox link)
  - `r1041_e82_400bps_sup_v420.zip` replaced by the v520 sup/hac models bundled in `reference_core.tar.gz`; `setup_pipeline.sh` now verifies their presence instead of downloading
- README: COSMIC section updated — added login link (https://cancer.sanger.ac.uk/cosmic/login) and replaced hardcoded `v100` with generic `v{version}` so instructions stay valid for future releases
- Removed `docs/pancan_devel_v5i_dictionary.txt` from repository — updated dictionary now distributed via Zenodo reference archive; README note pointing to `docs/` removed
- Renamed `occ_fusions_genes.txt` → `roi_fusions_genes.txt` and all related identifiers
  - Config param: `occ_fusion_genes_list` → `roi_fusion_genes_list` in `annotation.config` and `example.config`
  - Process input variable: `occ_fusions_genes` → `roi_fusions_genes` in `modules/annotation.nf`
  - Channel variable: `occ_fusion_genes_list_ch` → `roi_fusion_genes_list_ch` in `modules/annotation.nf`
  - Physical file renamed on disk: `data/reference/occ_fusions_genes.txt` → `roi_fusions_genes.txt`
  - README directory tree and notes updated accordingly
- Removed pan-cancer dictionary from `docs/` — updated file now distributed via Zenodo reference archive
  - `docs/pancan_devel_v5i_dictionary.txt` deleted from repository
  - README note pointing to `docs/` removed
- Removed ANNOVAR Perl scripts from repository (license restricts redistribution)
  - `annotate_variation.pl`, `coding_change.pl`, `convert2annovar.pl`, `table_annovar.pl` removed from git and added to `.gitignore`
  - README updated with download instructions from https://annovar.openbioinformatics.org
- COSMIC database no longer distributed — bundled `hg38_cosmic100coding2024.txt` is now a placeholder with empty IDs
  - README updated with full preparation commands and note that institutional registration is required
- README: added Sturgeon, Clair3 model, ANNOVAR, COSMIC, and update script documentation sections
- Moved `extract_roi` from `modules/mergebam.nf` into `modules/epi2me.nf`; ROI extraction now happens inside the epi2me workflow and the result is emitted as `occ_bam`
- Updated `main.nf` to remove the `occ_bams` argument from `epi2me()` calls and join annotation input via `epi2me_results.occ_bam` instead
- `extract_roi` now uses `task.cpus` instead of `params.threads` (fixes undefined-parameter warning)
- `sample_ids_bam.txt` delimiter handling now accepts both tab and space in all parsers
  - `modules/mergebam.nf`: changed `splitEachLine('\t')` to `splitEachLine(~/\t| /)`
  - `modules/epi2me.nf` and `main.nf`: changed `tokenize("\t")` to `trim().split(/\s+/)`
- Fixed SNV executive summary CLNSIG filter to catch combined ClinVar pathogenic classifications
  - Changed from exact match (`CLNSIG == "Pathogenic"`) to case-insensitive substring match
  - Now catches values like `"Pathogenic/Likely_pathogenic/risk_factor"`, `"Likely_pathogenic"`, `"Likely_pathogenic|Affects"`, etc.
  - Only affects the executive summary table; full SNV table is unchanged
- Fixed CLNSIG simplification to handle compound conflicting classifications
  - Previously only the bare `"Conflicting_classifications_of_pathogenicity"` was shortened to `"conflicting"`
  - Compound values like `"Conflicting_classifications_of_pathogenicity|risk_factor"` were left long and incorrectly passed the pathogenic filter
  - Now uses `sub()` to replace the long prefix in all compound forms → `"conflicting|risk_factor"` etc.
  - These values no longer match the pathogenic filter and are correctly excluded from the executive summary
- Added `"conflicting: Conflicting classifications of pathogenicity (ClinVar)"` to the SNV table legend so users understand the abbreviation

### `Fixed`
- Fixed `nextflow run main.nf -c conf/<annotation|epi2me|mergebam>.config` (the pattern `run_pipeline_singularity.sh`/`run_pipeline_docker.sh` use for every standalone run mode) failing immediately with `Unknown config attribute 'params.output_path'`
  - Root cause: the `--output_path` consolidation removed each config file's own local `output_path` default in favor of the single one declared in `nextflow.config`, but Nextflow's strict config validator doesn't reliably see a value set only in `nextflow.config`'s top-level `params {}` block when a *different* file is loaded via an explicit `-c` flag — only `includeConfig`-loaded files (the `run_mode_order`/`run_mode_epiannotation` path) saw it correctly, which is why this wasn't caught earlier
  - Fix: restored a local `output_path` default (same literal value as `nextflow.config`'s) in all three of `conf/annotation.config`, `conf/epi2me.config`, `conf/mergebam.config`, so each file parses correctly on its own via `-c`. `--output_path` (and the `--path_output` alias) still correctly override every derived path in every file either way, since CLI params take precedence over config-file defaults regardless of which file declares the fallback or how many do
- Fixed the "High-Confidence Copy Number Variation in Cancer Genes" table in the markdown PDF report only excluding chromosome **X**, not **Y**, despite its caption stating "no sex chromosomes"
  - `nextflow_markdown_pipeline_update_final.Rmd`: changed the filter from `!grepl("X", get(chrom_col))` to `!grepl("[XY]$", get(chrom_col))` so a chrY amplification/homozygous deletion is no longer shown alongside the autosomal-only table
- Fixed `bin/generate_report_singularity.sh` (standalone manual report re-run script) being out of sync with `nextflow_markdown_pipeline_update_final.Rmd`, which now requires at least 24 positional args (up to 32) — the script only passed 23, so any run would immediately fail with the Rmd's own `"Usage: Rscript report.R ..."` stop
  - Updated `routine_analysis/` path references to `routine_annotation/` (stale since the `analysis` → `annotation` rename)
  - Added `cramino` lookup under `routine_epi2me/{sample_id}/cramino/`, matching where the pipeline actually publishes it
  - Fixed `fusion_events`/`svannahtml` filenames to the current `classify_sv_v5.py` naming (`{sample_id}.sv_fusions_both_gbm.tsv`, `{sample_id}_roi_svanna_annotation.html`) instead of the old pre-rewrite/pre-rename names
  - Added the missing args: `protein_coding_bed`, `pipeline_version` (read from `nextflow.config`), `snv_depth_threshold`/`snv_gq_threshold`, `warning_img`, the three pancan classifier files, and `gbm_protein_fusion_events`
  - Updated `rmarkdown::render()`'s `output_file` arg index from `[23]` to `[24]` to match the new `output_pdf_file` position
  - Added the same tumor-content priority logic used by `modules/annotation.nf`'s `markdown_report` process: builds a per-sample `sample_ids_file` from the user-provided `sample_ids.txt` row when present, falling back to the ACE-calculated value at `routine_annotation/{sample_id}/cnv/ace/{sample_id}_ace_results/threshold_value.txt` when it isn't — previously the script always passed the raw global `sample_ids.txt` through, so tumor content silently showed as "N/A" whenever that file lacked a 2-column row for the sample
- Fixed LaTeX rendering error in `show_warning()` (markdown PDF report) when a warning message contains a literal `%` (e.g. tumor content/coverage thresholds)
  - Root cause: `%` is a comment character in LaTeX, so any unescaped `%` in the message text truncated the rest of the line
  - Fix: escape `%` to `\%` via `gsub("%", "\\\\%", message)` before passing the message to `cat()`
- Fixed Docker image name mismatches between `setup_docker.sh`/`setup_pipeline.sh` (Docker section) and the Singularity scripts/`conf/*.config` (which were correct)
  - `vilhelmmagnuslab/nanodx_env` → `vilhelmmagnuslab/nanodx_images_3feb25` (wrong/retired image name; Docker pull would have failed or pulled the wrong container)
  - `vilhelmmagnuslab/gviz_amd64` → `vilhelmmagnuslab/gviz_amd64ps` (missing `ps` suffix)
  - Also fixed the same `gviz_amd64` omission in `conf/annotation.config`'s Docker profile block, `conf/example.config`, `DOCKER_SETUP.md`, `SINGULARITY_SETUP.md`, `CONTAINERS.md`, `SOFTWARE_VERSIONS.md`, `versions.yml`, and `environment.yml`
- Fixed `Access to 'sturgeon.out' is undefined` error when running `--run_mode_annotation svannasv`
  - Root cause: `copy_results_to_summary` was guarded only by `params.run_mode_annotation`, but it also consumes MGMT-section outputs (`extract_epic`, `sturgeon`, `tsne_plot`) that never run in standalone `svannasv` mode
  - Fix: added an `mgmt_section_ran` guard so the copy step only runs when the MGMT section was actually invoked (`rmd`/`all` modes, `run_mode_order`, or `run_mode_epiannotation`)
- Fixed Sturgeon model warning text — now includes the actual Dropbox download link for `general.zip` instead of a generic "download from Zenodo" message
- Fixed `classify_sv_v5.py` allele-frequency lookup returning empty `SUPPORT`/`AF` for all records
  - Root cause: `extract_sv_info()` queried `INFO/AF`, but some Sniffles2 VCFs only declare `INFO/VAF`; querying a tag absent from the VCF header makes `bcftools query` fail outright (empty stdout), silently dropping `SUPPORT` too
  - Fix: check the VCF header for `AF` before querying; falls back to `.` if not declared (no `VAF` fallback, per user preference, since different Sniffles2 runs are not assumed interchangeable)
- Fixed non-deterministic BND fusion gene ordering in `classify_sv_v5.py`
  - Root cause: applying the BND ALT bracket's reverse-complement flag to the mate gene's strand made the inferred 5'/3' order depend on which of the two reciprocal BND records (own vs. mate) was processed first, giving a different `fusion_name` for the same physical junction depending on file order
  - Fix: 5'/3' inference now uses each gene's native strand only — verified to give the same, deterministic answer regardless of which reciprocal record is read first
- Fixed "no fusion" messages in the markdown PDF report being truncated mid-sentence
  - Root cause: the chunk lacked `results='asis'`, so a long unwrapped `cat()` string rendered in a fixed-width verbatim LaTeX block and was cut off at the page margin instead of wrapping
  - Fix: wrapped the messages with `strwrap(msg, width = 110)` before `cat()`, matching the pattern already used by other explanatory text blocks in the report
- Fixed `setup_pipeline.sh` extracting `reference_core.tar.gz` and `humandb.tar.gz` into the wrong directory, creating doubly-nested `data/reference/reference/...` and `data/humandb/humandb/...`
  - Root cause: both archives now contain a top-level `reference/`/`humandb/` directory, but were extracted into `${REFERENCE_DIR}`/`${HUMANDB_DIR}` (already pointing to `data/reference`/`data/humandb`)
  - Fix: both archives are now extracted into `${DATA_DIR}` so their top-level directory lands at the correct path
  - This also fixes a follow-on failure where `Assembly.zip` was reported "missing" and a broken fallback download produced a 0-byte file that failed checksum verification
- Fixed `download_file()` in `setup_pipeline.sh` always reporting success even when the download failed (e.g. HTTP 404)
  - Root cause: exit status was checked on the last command of a `wget | grep | sed | awk` pipeline, not on `wget` itself
  - Fix: capture `wget`'s exit code via `PIPESTATUS[0]`, use `curl -f` for curl, and verify the downloaded file is non-empty before declaring success
- Fixed `smart_sample_monitor_v2.sh` loading 0 samples when `set -eo pipefail` is active
  - Root cause: `((line_count++))` returns exit code 1 when count is 0, killing the subshell silently
  - Fix: changed to pre-increment `((++line_count))` and `((++valid_count))`
  - Changed `load_samples` output from `echo "${samples[@]}"` to `printf '%s\n'` for safe newline-separated capture
  - Changed sample capture from word-split string to `mapfile -t samples < <(load_samples)`
- Fixed `smart_sample_monitor_v2.sh` only logging one sample as completed when pipeline processes multiple samples
  - Root cause: completion check skipped samples already marked `completed` in memory from a prior run
  - Fix: log and count all samples with a report file present, regardless of prior status
- Fixed annotation module only processing 1 of N samples in `run_mode_order` and `run_mode_epiannotation`
  - Root cause: SNV/cramino barrier used `.cross()` which consumes the barrier signal once, silently dropping all samples after the first
  - Fix: replaced `.cross()` with `.combine()` so all samples pair with the single barrier signal
- Fixed `annotation:extract_epic` failing with `Unable to open file *.wf_mods.bedmethyl.gz`
  - Root cause: `intersectBed` in the container does not support gzip input natively
  - Fix: added `zcat -f` to decompress the bedmethyl file before passing to all `intersectBed` calls


- Added automated Zenodo upload script (`upload_to_zenodo.sh`) for reference file distribution
  - Supports creating new deposits, new versions, or uploading to existing drafts
  - Implements bucket-based upload API with progress bars
  - Includes metadata management and publishing workflow
  - Fixed multiple issues through versions 5.0-5.5 (stdout/stderr, variable scoping, Content-Type header)
- Added packaging script (`package_for_zenodo.sh`) to prepare reference files for Zenodo
  - Creates properly formatted archives: Assembly.zip, general.zip, humandb.tar.gz, reference_core.tar.gz, etc.
  - Handles file verification and size reporting
  - Provides upload instructions for both automated and manual workflows
- Added unified setup script (`setup_pipeline.sh`) for streamlined installation
  - Single command setup for both Docker and Singularity/Apptainer
  - Automatically downloads all reference files from Zenodo (DOI: 10.5281/zenodo.18802824)
  - Handles container downloads and Nextflow installation
  - Eliminates need for manual reference file downloads
- Added configurable SNV filtering thresholds in annotation configuration
  - `snv_depth_threshold` parameter (default: 10) for minimum sequencing depth filtering
  - `snv_gq_threshold` parameter (default: 10) for minimum Genotype Quality filtering
  - Filters variants in Markdown PDF reports while preserving all variants in raw VCF files
  - GQ filtering supports multiple values from different callers (keeps variant if ANY value meets threshold)
- Added comprehensive software version documentation
  - `SOFTWARE_VERSIONS.md` - Human-readable documentation of all tools and versions
  - `versions.yml` - Machine-readable YAML format for automation
  - `CONTAINERS.md` - Quick reference guide for container usage and troubleshooting
- Added VCF indexing (.tbi files) to epi2me:run_clairs_to process
  - Automatically creates tabix index files for ClairS-TO VCF outputs
  - Ensures downstream annotation processes can access indexed VCF files
  - Handles empty VCF files gracefully when no variants are found
- Added automatic log file organization
  - All Nextflow logs now written to `logs/` directory
  - Log filenames include run mode and sample ID for easy identification
  - Format: `trace-{mode}_{sample_id}_{timestamp}.txt`
  - HTML reports: `execution_report-{mode}_{sample_id}_{timestamp}.html`

### `Changed`
- Updated Zenodo record reference from 17589248 (v4) to 18802824 (v1)
  - New DOI: 10.5281/zenodo.18802824
  - Concept DOI: 10.5281/zenodo.18802823
  - Updated in `setup_pipeline.sh` to download from new record
- Simplified reference file structure to avoid redundant file movements
  - Files are now extracted directly to their final locations
  - `general.zip` remains compressed (required for Sturgeon classifier)
  - Other archives (Assembly.zip, r1041_e82_400bps_sup_v420.zip, svanna-data.zip) are automatically extracted
- Updated README.md to reflect automated setup workflow
  - Documented unified `setup_pipeline.sh` usage for both Docker and Singularity
  - Removed external download requirement for gencode.v48.annotation.gff3 (now included in reference_core.tar.gz)
  - Updated Quick Start section with automated setup commands
  - Simplified Required Reference Data section to emphasize automation
- Removed deprecated documentation files
  - `ZENODO_FILES_GUIDE.md` (superseded by packaging script)
  - `ZENODO_UPLOAD_GUIDE.md` (superseded by upload script)
  - `smart_sample_monitor.sh` (unused utility)
- **BREAKING**: Renamed "analysis" to "annotation" throughout the entire pipeline
  - Module renamed: `modules/analysis.nf` → `modules/annotation.nf`
  - Config renamed: `conf/analysis.config` → `conf/annotation.config`
  - Run mode renamed: `--run_mode_analysis` → `--run_mode_annotation`
  - Run mode renamed: `--run_mode_epianalyse` → `--run_mode_epiannotation`
  - Directory renamed: `routine_analysis/` → `routine_annotation/`
  - Updated all documentation, scripts, and configuration files
- Updated SNV variant caller abbreviations in reports
  - Changed ClairS-TO abbreviation from "C" to "S_TO" for clarity
  - Updated legend: "P:Clair3 Pileup, M:Clair3 Merged and S_TO:ClairS-TO Somatic tumour-only"
- Renamed process `run_nn_classifier` to `crossNN` for clarity
  - Updated in `modules/annotation.nf` (7 occurrences)
  - Updated in `conf/annotation.config`
  - Updated in `conf/example.config`
- Updated smart_sample_monitor scripts for consistency
  - `smart_sample_monitor_v2.sh`: Changed variable names from `analysis_config` → `annotation_config`
  - `smart_sample_monitor.sh`: Changed variable names from `analysis_config` → `annotation_config`
- Updated setup scripts
  - `setup_docker.sh`: Updated pipeline mode examples and config file references
  - `setup_singularity.sh`: Updated default config, directory structure, and mode examples
  - `run_pipeline_conda.sh`: Updated variable names and config file references
- Enhanced README.md documentation
  - Added SNV Filtering Configuration section with examples
  - Updated all pipeline mode references to use "annotation" terminology
  - Added SNV mode to epi2me and annotation module options
  - Updated container and configuration file references
- Modified ClairS-TO VCF file access in annotation workflow
  - Changed from passing individual VCF files to using clairsto_output_dir
  - Ensures .tbi index files are accessible alongside VCF files
  - Fixes "could not retrieve index file" errors in run_mode_order

### `Fixed`
- Fixed "tabix: command not found" error in run_mode_order
  - Root cause: VCF files from epi2me lacked .tbi index files in run_mode_order
  - Solution: Added tabix indexing to epi2me:run_clairs_to process
  - Removed redundant tabix calls from annotation:clairs_to_annotate process
- Fixed bcftools concat index file access issues
  - Updated annotation:clairs_to_annotate to reference VCF files via clairsto_output_dir
  - Ensures both .vcf.gz and .vcf.gz.tbi files are accessible in same directory
- Fixed trace-*.txt files cluttering pipeline root directory
  - Implemented automatic log organization to `logs/` directory
  - Moved 197+ existing trace files to organized location

## [1.0.1] - 2024-11-14

### `Added`
- Added `--run_mode_epianalyse` pipeline execution mode to run Epi2me and Analysis modules sequentially when merged BAM files already exist
- Added comprehensive "Pipeline Run Modes" documentation table in README.md
- Added BED file format validation notes in README.md

### `Fixed`
- Fixed tumor content not appearing in PDF report when user provides 2-column `sample_ids.txt` file (sample_id + tumor_content)
  - Updated `modules/analysis.nf` (lines 862-895) to always create local `sample_file.txt` in work directory
  - Implemented priority logic: user-provided tumor content → ACE-calculated tumor content → no tumor content
  - Resolved issue where `sample_ids.txt` was passed as string value instead of staged file in `run_mode_analysis`
- Fixed circos plot always generating empty output files
  - Updated `modules/analysis.nf` (lines 437-468) to properly detect gzipped VCF files (.vcf.gz)
  - Added gzip detection: uses `zcat` for compressed files, `grep` for uncompressed files
  - Added graceful error handling when vcf2circos fails (creates empty placeholder instead of pipeline failure)
- Fixed BED file formatting errors in `OCC.protein_coding.bed`
  - Corrected line 204: Removed trailing tab character (was causing 11 fields error)
  - Corrected line 206: Converted spaces to tabs for proper BED format
  - Corrected line 208: Removed extra field (11th field)
  - Corrected line 209: Removed extra fields (11th and 12th fields)
  - All 208 lines now have proper 10-field BED format required by bedtools

### `Changed`
- Consolidated BED file usage: replaced `occ_snv_screening` parameter with `occ_protein_coding_bed` throughout pipeline
  - Updated `modules/analysis.nf`: Replaced all 4 occurrences of `occ_snv_screening` with `occ_protein_coding_bed`
  - Updated `conf/analysis.config`: Removed `occ_snv_screening` parameter definition
  - Updated `conf/example.config`: Removed `occ_snv_screening` parameter definition
  - Unified protein-coding region file usage across mergebam, SNV screening, and analysis modules
- Enhanced README.md documentation
  - Added pipeline execution mode flags to module headers
  - Added usage examples for `--run_mode_epianalyse` mode
  - Updated reference files section to document `OCC.protein_coding.bed` usage and requirements
  - Improved directory structure examples to reflect current file naming
  - Fixed typo: "Zenado" → "Zenodo"
  - Improved tool name capitalization consistency (Clair3, ClairS-TO)

### `Removed`
- Removed redundant `OCC.SNV.screening.bed` reference file parameter (consolidated into `OCC.protein_coding.bed`)

## [1.0dev] - 2025-01-16

### `Added`
- Fusion event exon/intron annotation pipeline with new Python scripts:
  - `bin/breaking_point_bed_translocation_exon.py` - Extract breakpoints from VCF to BED format
  - `bin/create_gff3_with_introns.py` - Calculate intron regions from exon boundaries in GFF3 files
  - `bin/remove_duplicate_report_exon.py` - Process intersectBed output to extract gene and feature information
  - `bin/summarize_fusion_features.py` - Consolidate fusion annotations with exon/intron/CDS/UTR/intergenic features
  - `bin/annotate_intergenic_breakpoints.py` - Add intergenic annotations for unannotated breakpoints
- Enhanced report generation (`bin/nextflow_markdown_pipeline_update_finalexecsummary.Rmd`) with:
  - Conditional EGFR section (only shown if EGFR is in CNV table)
  - Conditional SNV explanatory text (only shown if SNVs are detected)
  - Italic formatting for all gene names in tables (SNV, CNV, Fusion Events)
  - *TERT*p formatting for TERT promoter variants
  - LaTeX packages for preventing title/content page break separation (`needspace`, `etoolbox`, `titlesec`)
- Enhanced t-SNE plotting script (`bin/crossnn_tsne_fixedupdate.R`) with improved styling and bigger/bolder unknown cross symbols
- Singularity-based report generation script (`bin/generate_report_singularity.sh`)
- Crossnnumap container image support in setup scripts (`setup_singularity.sh`, `setup_docker.sh`)
- Dockerfile for crossnnumap container (`dockerfiles/Dockerfile_tsne`)
- Enhanced MGMT methylation table in reports with percentage values and improved headers
- Comprehensive `.gitignore` patterns to exclude large output directories and temporary files
- Added AA Change column to SNV summary table in executive summary report (`bin/nextflow_markdown_pipeline_update_finalexecsummary.Rmd`)
- Added placeholder regions for acrocentric chromosome p-arms (chr13, chr14, chr15, chr21, chr22) in CNV plots to display empty space instead of missing data

### `Fixed`
- Fixed t-SNE plot process failure in `--run_mode_analysis rmd` mode
- Corrected R environment handling in Nextflow configuration to prevent conda conflicts
- Fixed memory allocation for t-SNE plot process (increased to 75 GB)
- Corrected UMAP parameters in t-SNE plotting (`--umap-n-neighbours 10`, `--umap-min-dist 0.5`, `--umap-pca-dim 100`)
- Fixed data loading in enhanced t-SNE script to use correct probe IDs (`Illumina_ID`)
- Resolved plotting issues with unknown cross symbols in t-SNE visualizations

### `Changed`
- Updated `modules/analysis.nf`:
  - Enhanced `svannasv_fusion_events` process to add exon/intron annotation pipeline
  - Integrated new Python scripts for fusion feature extraction
  - Added GFF3 enhancement step to include calculated introns
  - Added fusion event filtering to report only complete events (with both start and end breakpoints)
- Updated `modules/epi2me.nf` with fusion annotation workflow
- Updated `modules/analysis.nf` to use enhanced t-SNE script with corrected parameters
- Modified `nextflow.config` to conditionally disable R environment clearing for RMD mode
- Updated MGMT table headers in reports:
  - "Mean Methylation Pyro" → "Mean Methylation, CpG 76–79 (%)"
  - "Mean Methylation Full" → "Mean Methylation, CpG 1–98 (%)"
  - "Classification by Pyro" → "Classification by CpG 76–79"
  - "Classification by Full" → "Classification by CpG 1–98"
- Converted MGMT methylation values to percentages in final reports
- Enhanced SNV summary table processing to extract and display protein changes (p.XXX notation) in AA Change column
- Improved CNV visualization (`bin/CNV_function_new_update.R`) to correctly represent acrocentric chromosomes with visual empty space for missing p-arm regions

### `Removed`
- Obsolete `bin/generate_report.sh` (replaced by Singularity version)
- Obsolete `bin/nextflow_markdown_pipeline_update_final9sep.Rmd` (replaced by updated version)

### `Dependencies`
- Added crossnnumap container image for enhanced t-SNE plotting
- Updated R package dependencies for improved visualization

### `Deprecated`

---

## Release Links

[Unreleased]: https://github.com/VilhelmMagnusLab/DIANA/compare/v1.0.20...HEAD
[1.0.20]: https://github.com/VilhelmMagnusLab/DIANA/compare/v1.0.19...v1.0.20
[1.0.19]: https://github.com/VilhelmMagnusLab/DIANA/compare/v1.0.18...v1.0.19
[1.0.1]: https://github.com/VilhelmMagnusLab/nWGS_pipeline/compare/v1.0dev...v1.0.1
[1.0dev]: https://github.com/VilhelmMagnusLab/nWGS_pipeline/releases/tag/v1.0dev 