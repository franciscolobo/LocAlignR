# Alignment visualization

[User guide](user-guide.md) · [Exports](exports.md)

## Reading the results table

An HSP is a local aligned segment. Hit identifiers may recur within or across query iterations. Use query number, hit and HSP together to distinguish records. Identity is the aligner's identity count divided by alignment length (columns). Bit score and E-value are supplied by the engine; LocAlignR does not recompute them. Query span (%) is the inclusive native-coordinate interval of one HSP divided by query length, not the fraction of identical residues. Overlapping HSPs must not be summed to estimate coverage.

## Pairwise alignment

Choose a table row, then **Pairwise alignment**. Select the HSP and inspect the aligned query, midline and subject, plus statistics and full alignment details. **Display** controls coloring, columns per block (20–120) and font size (10–22 px). Match coloring separates identities, positives, mismatches and gaps. Protein-level alignments also offer amino acid properties and Clustal-style fixed residue colors (not a context-dependent multiple alignment consensus). Plain text is available for copying.

A masked identity is a protein-level column where an X opposite a known residue (or stop) is supported as identical by the reported midline. Such positions receive neutral coloring rather than ordinary mismatch coloring. This is evidence from the aligner, not a reconstruction of the original residue. X characters and reported scores are preserved. Other X positions are not automatically classified as masked identities.

## HSP overview

Choose a query. Each track is a hit, with its HSPs plotted along the query; overlaps can occupy separate subtracks. Colors can encode identity, bit score, E-value or taxonomic phylum. Rank hits by best bit score, lowest E-value, highest HSP identity or union query coverage. Union coverage counts each covered native query position once, including overlapping intervals. The scope can be all returned hits or follow results-table filters. The hit limit defaults to 30 and can be increased to 100; rendering also has an HSP cap (3,000). Consult displayed counts for omissions. Click an HSP to inspect it.

## Alignment architecture

For the selected hit, choose **Connecting ribbons** or **HSP dot plot** under Display. Ribbons link query and subject interval endpoints; crossed ribbons indicate opposite relative direction for that HSP. The dot plot connects HSP endpoints, not individual residue matches or a sliding-window sequence comparison. Positive slopes indicate the same relative direction; negative slopes indicate opposite directions. Gaps within HSPs are not resolved in these plots. Multiple HSPs can overlap or coincide, particularly in translated searches.

| HSP display | Behavior |
| --- | --- |
| Highlight selected (default) | Selected segment emphasized, other segments faint gray |
| All HSPs | All valid segments with their assigned colors |
| Selected only | Show just the selected segment |

Click an HSP or change the pairwise HSP selection to update the emphasis. Color by identity, bit score or HSP. Hover for endpoints, frames and score information. Equal native units use equal coordinate scales in the dot plot; mixed nucleotide/protein axes use independent scales, so slope magnitude is not directly comparable.

## Native coordinates and frames

Coordinates are 1-based and inclusive. The sequence strings for translated searches are amino acids even where the coordinates refer to nucleotides. A translated residue consumes three nucleotides; gaps consume no coordinate on the gapped side.

| Program | Query units | Subject units |
| --- | --- | --- |
| blastp | aa | aa |
| blastn | nt | nt |
| blastx | nt | aa |
| tblastn | aa | nt |
| tblastx | nt | nt |

DIAMOND uses the blastp/blastx conventions. For translated axes, a valid signed frame determines direction even if XML endpoints are ascending. Example: query XML 1021–1338, frame -1, is displayed from 1338 toward 1021; a subject 1–318 with frame -1 is displayed from 318 toward 1. Both have the same relative orientation. Raw endpoints remain unchanged in data exports. Native protein and untranslated nucleotide axes use endpoint order. Unknown translated frame falls back to endpoint order.

These displays summarize returned local alignments; they do not establish orthology, evolutionary relationships or statistical significance beyond the underlying search.
