-- Abschnitt im Zusatzmodul-Manager.
return {
  sectionsForTopOfDialog = function(f)
    return {
      {
        title = "Bearbeitete Fotos sichern",
        f:row { f:static_text { title = "Autor: Roland Brunner" } },
      },
    }
  end,
}
