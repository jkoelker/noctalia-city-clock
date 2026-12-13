local view = require("./panel.luau")

function onOpen() view.open(true) end
onClose = view.close
onHourHover = view.hover
onFrameTick = view.frame
onConfigChanged = view.configChanged
update = view.update
