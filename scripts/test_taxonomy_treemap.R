source('inst/app/R/22_taxonomy_treemap.R')
n <- data.frame(taxid=c('1','2','3','4','5','6'),parent_taxid=c('1','1','2','2','1','3'),
 name=c('root','A','A1','A2','B','strain'),rank=c('no rank','class','species','species','class','strain'),
 direct_sequence_count=c(0,1,2,3,4,5))
u <- localignr_treemap_units(n,'sequences')
g <- localignr_treemap_groups(n,u,'1','class','species')
stopifnot(sum(g$count)==15,sum(g$count[g$outer=='2'])==11,sum(g$count[g$outer=='2' & g$inner=='3'])==7,
 sum(g$count[g$outer=='2' & g$inner==''])==1)
t <- localignr_treemap_layout(g)
stopifnot(all(abs((t$xmax-t$xmin)*(t$ymax-t$ymin)-t$count/sum(t$count))<1e-10))
stopifnot(sum(localignr_treemap_groups(n,u,'2','species','none')$count)==11,
 sum(localignr_treemap_groups(n,localignr_treemap_units(n,'species'),'1','class','none')$count)==2,
 sum(localignr_treemap_groups(n,localignr_treemap_units(n,'tips'),'1','class','none')$count)==3,
 nrow(localignr_treemap_groups(n,u,'absent','class','none'))==0)
stopifnot(localignr_treemap_at(t,list(x=mean(c(t$xmin[1],t$xmax[1])),y=mean(c(t$ymin[1],t$ymax[1]))))$count==t$count[1])
cat('PASS: treemap partition, nested ranks, missing ranks, area conservation, metrics and tile lookup.\n')

a <- localignr_treemap_eligible(n,list(mode='include',ids=c('2','3')))
stopifnot(sum(a$direct_sequence_count)==11, nrow(a)==5,
 a$subtree_sequence_count[a$taxid=='1']==11,
 a$observed_species_count[a$taxid=='1']==2,
 a$observed_tip_count[a$taxid=='1']==2)
b <- localignr_treemap_eligible(n,list(mode='exclude',ids=c('3','4')))
stopifnot(sum(b$direct_sequence_count)==5, setequal(b$taxid,c('1','2','5')),
 b$observed_tip_count[b$taxid=='1']==2, b$observed_species_count[b$taxid=='1']==0)
c <- localignr_treemap_eligible(n,list(mode='include',ids='6'))
stopifnot(sum(c$direct_sequence_count)==5, setequal(c$taxid,c('1','2','3','6')),
 c$observed_species_count[c$taxid=='1']==1)
stopifnot(identical(localignr_treemap_eligible(n,NULL),n),
 nrow(localignr_treemap_eligible(n,list(mode='exclude',ids='1')))==0,
 inherits(try(localignr_treemap_eligible(n,list(mode='include',ids='999')),silent=TRUE),'try-error'))
cat('PASS: eligible composition, nested filters, exclusion, induced species and tips.\n')
