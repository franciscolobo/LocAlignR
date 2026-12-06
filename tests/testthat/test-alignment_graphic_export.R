test_that('standalone SVG has white background, dimensions and escaped text', {
  svg <- localignr_graphic_svg('<rect x="5" y="5" width="10" height="10"/>',100,'Query & <subject>',
    notes='Native coordinates',labels=c('A & B','<25%'),colors=c('#123456','#abcdef'))
  doc <- XML::xmlParse(svg,asText=TRUE,useInternalNodes=TRUE)
  root <- XML::xmlRoot(doc)
  expect_equal(XML::xmlName(root),'svg')
  expect_equal(XML::xmlGetAttr(root,'width'),'960')
  expect_match(svg,'fill="#ffffff"',fixed=TRUE)
  expect_match(svg,'A &amp; B',fixed=TRUE)
  expect_match(svg,'&lt;25%',fixed=TRUE)
  file <- tempfile(fileext='.svg'); on.exit(unlink(file),add=TRUE)
  localignr_write_graphic(svg,file)
  expect_equal(paste(readLines(file,encoding='UTF-8'),collapse='\n'),svg)
  expect_error(localignr_write_graphic(NULL,file),'No graphic')
})

test_that('PNG dimensions are derived from physical width and DPI with bounded memory', {
  svg <- '<svg xmlns="http://www.w3.org/2000/svg" width="960" height="480"/>'
  expect_equal(localignr_graphic_png_size(svg,8,300),c(width=2400L,height=1200L))
  expect_equal(localignr_graphic_png_size(svg,4,600),c(width=2400L,height=1200L))
  expect_error(localignr_graphic_png_size(svg,20,600),'pixel')
  expect_error(localignr_graphic_png_size(svg,0,300),'width')
  expect_error(localignr_graphic_png_size(svg,8,123),'DPI')
})

test_that('optional PDF and PNG conversions produce valid files', {
  skip_if_not_installed('rsvg')
  svg <- localignr_graphic_svg('<rect width="20" height="20" fill="red"/>',100,'Example')
  file <- tempfile(fileext='.pdf'); on.exit(unlink(file),add=TRUE)
  localignr_write_graphic(svg,file,'pdf')
  expect_equal(rawToChar(readBin(file,'raw',n=5)),'%PDF-')
  skip_if_not_installed('png')
  img <- tempfile(fileext='.png'); on.exit(unlink(img),add=TRUE)
  localignr_write_graphic(svg,img,'png',2,150)
  bitmap <- png::readPNG(img,info=TRUE)
  expect_equal(dim(bitmap)[2],300L)
  expect_equal(dim(bitmap)[1],unname(localignr_graphic_png_size(svg,2,150)['height']))
  expect_equal(as.numeric(attr(bitmap,'info')$dpi),c(150,150),tolerance=.01)
})

test_that('graphic export controls have no nested disclosure and retain download inputs', {
  ui <- as.character(localignr_graphic_export_controls('test_graphic'))
  expect_false(grepl('<details',ui,fixed=TRUE))
  for (suffix in c('format','width','dpi','download')) {
    expect_match(ui,paste0('id="test_graphic_',suffix,'"'),fixed=TRUE)
  }
  expect_match(ui,'Download figure',fixed=TRUE)
  expect_match(ui,'value="svg"',fixed=TRUE)
})
