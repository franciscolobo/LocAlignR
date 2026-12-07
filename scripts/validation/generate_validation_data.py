#!/usr/bin/env python3
"""Regenerate the bundled synthetic FASTA files (Python standard library only)."""
from pathlib import Path
import random
r = random.Random(62026)
out = Path(__file__).resolve().parents[2] / 'test_data/scientific_validation'
out.mkdir(parents=True, exist_ok=True)
aa = 'ACDEFGHIKLMNPQRSTVWY'
codon = dict(zip(aa, 'GCT TGT GAT GAA TTT GGT CAT ATT AAA CTG ATG AAT CCT CAA CGT TCT ACT GTT TGG TAT'.split()))
def protein(n): return ''.join(r.choices(aa,k=n))
def dna(s): return ''.join(codon[x] for x in s)
def rc(s): return s.translate(str.maketrans('ACGT','TGCA'))[::-1]
def write(name, records):
    with (out/name).open('w', newline='\n') as f:
        for name, s in records.items():
            f.write('>'+name+'\n'+'\n'.join(s[i:i+60] for i in range(0,len(s),60))+'\n')
a,b = protein(150),protein(120)
mut = list(a)
for i in range(7,140,13): mut[i] = aa[(aa.index(mut[i])+5)%len(aa)]
mut = ''.join(mut)
gapped = mut[:45]+protein(8)+mut[45:95]+mut[101:]
pq = {'q_exact':a,'q_partial':a[30:120],'q_two_domains':a+protein(190)+b,'q_nohit':protein(120)}
ps = {'s_exact':a,'s_gapped':gapped,'s_two_domains':a+protein(190)+b,'s_reordered':b+protein(180)+a,'s_partial':a[25:125]}
nq = {k:dna(v) for k,v in pq.items()}
nq['q_frame2']='A'+dna(a)+'GG'
nq['q_reverse_frame2']=rc('A'+dna(a)+'GG')
ns = {k:dna(v) for k,v in ps.items()}
ns['s_reverse_frame2']=rc('A'+dna(a)+'GG')
write('protein_queries.faa',pq);write('protein_subjects.faa',ps)
write('nucleotide_queries.fna',nq);write('nucleotide_subjects.fna',ns)
