# Standalone graphics share the same geometry as the interactive renderers.
localignr_graphic_svg <- function(pieces, height, title, notes=character(), labels=character(), colors=character()) {
  esc <- function(x) as.character(htmltools::htmlEscape(enc2utf8(as.character(x))))
  txt <- function(x,y,s) sprintf('<text x="%d" y="%d">%s</text>',x,y,esc(s))
  lines <- unlist(lapply(c(title, notes), function(x) strwrap(as.character(x), width=105)), use.names=FALSE)
  header <- 20L + 17L*length(lines)
  footer <- if(length(labels)) 24L + 20L*length(labels) else 12L
  H <- height + header + footer
  legend <- if(length(labels)) unlist(lapply(seq_along(labels), function(i) {
    y <- header+height+20L*i
    c(sprintf('<rect x="12" y="%d" width="13" height="13" fill="%s" stroke="#94a3b8"/>',y-11L,colors[i]),txt(32,y,labels[i]))
  }),use.names=FALSE) else character()
  paste0('<?xml version="1.0" encoding="UTF-8"?>\n',
    '<svg xmlns="http://www.w3.org/2000/svg" width="960" height="',H,'" viewBox="0 0 960 ',H,'" font-family="sans-serif" font-size="12" fill="#334155">',
    '<title>',esc(title),'</title><rect width="960" height="',H,'" fill="#ffffff"/>',
    '<style>.lar-hsp-segment.lar-hsp-selected{stroke:#e38b20;stroke-width:2}.lar-architecture-hsp.lar-hsp-selected polygon{stroke:#e38b20;stroke-width:2}.lar-architecture-hsp.lar-hsp-selected line:first-of-type{stroke:#e38b20;stroke-width:5}</style>',
    paste(vapply(seq_along(lines),function(i) txt(12,17L*i,lines[i]),character(1)),collapse=''),
    '<g transform="translate(0 ',header,')">',paste(pieces,collapse=''),'</g>',paste(legend,collapse=''),'</svg>')
}

localignr_graphic_formats <- function() {
  choices <- c('SVG (editable vector)'='svg')
  if(requireNamespace('rsvg',quietly=TRUE)) {
    choices <- c(choices,'PDF (vector)'='pdf')
    if(requireNamespace('png',quietly=TRUE)) choices <- c(choices,'PNG (high resolution)'='png')
  }
  choices
}

localignr_graphic_png_size <- function(svg, width_in=8, dpi=300) {
  if(length(width_in)!=1L || !is.finite(width_in) || width_in<1 || width_in>20 ||
     length(dpi)!=1L || !dpi %in% c(150,300,600)) stop('Choose a width of 1–20 inches and 150, 300 or 600 DPI.',call.=FALSE)
  root <- XML::xmlRoot(XML::xmlParse(svg,asText=TRUE,useInternalNodes=TRUE))
  w <- as.numeric(XML::xmlGetAttr(root,'width')); h <- as.numeric(XML::xmlGetAttr(root,'height'))
  if(!is.finite(w)||!is.finite(h)||w<=0||h<=0) stop('Invalid graphic dimensions.',call.=FALSE)
  px <- round(width_in*dpi); py <- max(1,round(px*h/w))
  if(px*py>4e7 || max(px,py)>30000) stop('PNG exceeds the 40-million-pixel or 30,000-pixel side limit. Reduce width or DPI, or export SVG/PDF.',call.=FALSE)
  c(width=as.integer(px),height=as.integer(py))
}

localignr_write_graphic <- function(svg, file, format='svg', width_in=8, dpi=300) {
  if(is.null(svg)||length(svg)!=1L||!nzchar(svg)) stop('No graphic is available to export.',call.=FALSE)
  if(!format %in% unname(localignr_graphic_formats())) stop('Requested export format is unavailable.',call.=FALSE)
  tmp <- tempfile(fileext=paste0('.',format)); on.exit(unlink(tmp),add=TRUE)
  if(format=='svg') writeLines(enc2utf8(svg),tmp,useBytes=TRUE) else if(format=='pdf') {
    rsvg::rsvg_pdf(charToRaw(enc2utf8(svg)),file=tmp)
  } else {
    size <- localignr_graphic_png_size(svg,width_in,dpi)
    bitmap <- rsvg::rsvg(charToRaw(enc2utf8(svg)),width=size[['width']],height=size[['height']])
    png::writePNG(bitmap,target=tmp,dpi=dpi)
  }
  if(!file.exists(tmp)||file.info(tmp)$size<=0||!file.copy(tmp,file,overwrite=TRUE)) stop('Could not write graphic export.',call.=FALSE)
  invisible(file)
}

localignr_graphic_export_controls <- function(prefix) {
  choices <- localignr_graphic_formats()
  shiny::tags$div(class='lar-graphic-export-options',
    shiny::selectInput(paste0(prefix,'_format'),'Format',choices,selected='svg',selectize=FALSE),
    shiny::conditionalPanel(sprintf("input['%s_format'] === 'png'",prefix),
      shiny::numericInput(paste0(prefix,'_width'),'Image width (inches)',8,min=1,max=20,step=.5),
      shiny::selectInput(paste0(prefix,'_dpi'),'Resolution (DPI)',c(150,300,600),selected=300,selectize=FALSE)),
    if(!all(c('png','pdf') %in% unname(choices))) shiny::tags$p(class='lar-hint','Optional formats: install rsvg (PDF) and png (PNG) in the LocAlignR R environment, then restart.'),
    shiny::downloadButton(paste0(prefix,'_download'),'Download figure',class='btn-sm'))
}

localignr_graphic_download <- function(input, prefix, get_svg, stem) {
  format <- function() input[[paste0(prefix,'_format')]] %||% 'svg'
  shiny::downloadHandler(filename=function() paste0(stem(),'.',format()),
    content=function(file) {
      tryCatch(localignr_with_operation("Exporting graphic",function(update) {
        update("Preparing SVG graphic")
        svg <- get_svg()
        update(paste("Writing",toupper(format()),"graphic"))
        localignr_write_graphic(svg,file,format(),
          input[[paste0(prefix,'_width')]] %||% 8,as.numeric(input[[paste0(prefix,'_dpi')]] %||% 300))
      }),
        error=function(e) {shiny::showNotification(conditionMessage(e),type='error'); stop(e)})
    },contentType=NULL)
}
