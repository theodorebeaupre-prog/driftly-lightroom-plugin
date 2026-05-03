local LrTasks = import 'LrTasks'

LrTasks.startAsyncTask(function()
  require 'Settings'.show()
end)
