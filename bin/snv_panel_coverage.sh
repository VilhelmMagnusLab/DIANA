#!/usr/bin/env bash
# snv_panel_coverage.sh - coverage of the SNV panel genes and hotspots in a ROI BAM.
#
# Usage: snv_panel_coverage.sh <roi.bam> <panel.bed> <hotspots.bed> <min_depth> <out_genes.tsv> <out_hotspots.tsv>
#
#   panel.bed     roi.protein_coding.bed (GENCODE gene spans; gene_name read from column 10)
#   hotspots.bed  assets/snv_panel/snv_hotspots.bed (chrom start end name gene strand; '#' lines ignored)
#   min_depth     depth needed to call a position "covered" (params.snv_depth_threshold, as for the SNV filter)
#
# Genes:    gene chrom start end length mean_depth pct_bases_ge_min_depth reads
#           (start is 1-based; coverage is over the whole gene span, introns included)
# Hotspots: hotspot gene chrom start end min_depth mean_depth status
#           status: covered (min depth >= min_depth), low_coverage (0 < min depth < min_depth), no_coverage
#
# Depth counts reads as samtools does by default (unmapped, secondary, QC-fail and duplicate reads excluded);
# deletions are not counted (bedcov -j).
set -euo pipefail

if [ $# -ne 6 ]; then
    sed -n '2,4p' "$0" >&2
    exit 1
fi
BAM=$1; PANEL=$2; HOTSPOTS=$3; MIN_DEPTH=$4; OUT_GENES=$5; OUT_HOTSPOTS=$6

for f in "$BAM" "$PANEL" "$HOTSPOTS"; do
    [ -s "$f" ] || { echo "ERROR: input file missing or empty: $f" >&2; exit 1; }
done
[[ "$MIN_DEPTH" =~ ^[0-9]+$ ]] || { echo "ERROR: min_depth must be a whole number, got '$MIN_DEPTH'" >&2; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# ---- Genes ----
# Name each region by gene_name, else its Ensembl ID, else its coordinates; drop exact duplicate rows.
awk -F'\t' 'BEGIN{OFS="\t"} !/^#/ && NF>=3 {
    g=""; if (match($10, /gene_name=[^;]+/)) g=substr($10, RSTART+10, RLENGTH-10);
    if (g=="" && $4!="" && $4!=".") g=$4;
    if (g=="") g="region_"$1":"$2+1"-"$3;
    print $1,$2,$3,g }' "$PANEL" | sort -u | sort -k1,1 -k2,2n > "$TMP/genes.bed"

# bedcov columns appended: summed depth, bases with depth >= MIN_DEPTH (-d), read count (-c)
samtools bedcov -j -d "$MIN_DEPTH" -c "$TMP/genes.bed" "$BAM" > "$TMP/genes.cov"

{
    printf "gene\tchrom\tstart\tend\tlength\tmean_depth\tpct_bases_ge_%sx\treads\n" "$MIN_DEPTH"
    awk -F'\t' 'BEGIN{OFS="\t"} {
        len=$3-$2; mean=(len>0)?$5/len:0; pct=(len>0)?100*$6/len:0;
        printf "%s\t%s\t%d\t%d\t%d\t%.1f\t%.1f\t%d\n", $4, $1, $2+1, $3, len, mean, pct, $7 }' "$TMP/genes.cov" \
    | sort -k1,1
} > "$OUT_GENES"

# ---- Hotspots ----
printf "hotspot\tgene\tchrom\tstart\tend\tmin_depth\tmean_depth\tstatus\n" > "$OUT_HOTSPOTS"
grep -v '^#' "$HOTSPOTS" | awk 'NF>=4' | while IFS=$'\t' read -r chrom start end name gene _rest; do
    region="${chrom}:$((start + 1))-${end}"
    samtools depth -a -r "$region" "$BAM" | awk -F'\t' -v name="$name" -v gene="${gene:-.}" \
        -v chrom="$chrom" -v s="$((start + 1))" -v e="$end" -v md="$MIN_DEPTH" '
        { n++; sum+=$3; if (n==1 || $3<min) min=$3 }
        END {
            if (n==0) { min=0; mean=0 } else { mean=sum/n }
            status = (min>=md) ? "covered" : (min>0 ? "low_coverage" : "no_coverage")
            printf "%s\t%s\t%s\t%d\t%d\t%d\t%.1f\t%s\n", name, gene, chrom, s, e, min, mean, status }'
done >> "$OUT_HOTSPOTS"

echo "SNV panel coverage: $(($(wc -l < "$OUT_GENES") - 1)) regions -> $OUT_GENES"
echo "SNV hotspot coverage: $(($(wc -l < "$OUT_HOTSPOTS") - 1)) hotspots -> $OUT_HOTSPOTS"
