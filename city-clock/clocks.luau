local view = require("./panel.luau")

function onOpen() view.open(false) end
onClose = view.close
onFrameTick = view.frame
onConfigChanged = view.configChanged
update = view.update
