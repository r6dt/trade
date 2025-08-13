-- Автоматическая выдача питомцев ботом для Grow a Garden
-- Этот скрипт работает на аккаунте бота и автоматически выдает питомцев покупателям

-- Конфигурация для локального сервера
getgenv().BotConfig = {
    BackendURL = "http://localhost:3001/api", -- Локальный backend сервер
    BotUsername = "", -- Имя бота будет определено автоматически
    CheckInterval = 1, -- Интервал проверки новых заказов (в секундах) - уменьшил для быстрого отклика
    DiscordWebhook = "", -- Discord webhook для уведомлений (опционально)
    AutoLeaveAfterDelivery = true, -- Автоматически покидать сервер после выдачи
    WaitTimeAfterDelivery = 1, -- Время ожидания после выдачи перед выходом
    MaxRetries = 3, -- Максимальное количество попыток выдачи
    DebugMode = true, -- Режим отладки
    LocalServerMode = true, -- Режим локального сервера
    TestMode = true -- Тестовый режим (бесплатные покупки)
}

-- Сервисы
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")

-- GUI для отображения статуса бота
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "BotDeliveryGUI"
ScreenGui.Parent = game.Players.LocalPlayer:WaitForChild("PlayerGui")

local Frame = Instance.new("Frame")
Frame.Name = "BotFrame"
Frame.Size = UDim2.new(0, 400, 0, 300)
Frame.Position = UDim2.new(0, 10, 0, 10)
Frame.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
Frame.BorderSizePixel = 0
Frame.Parent = ScreenGui

local UICorner = Instance.new("UICorner")
UICorner.CornerRadius = UDim.new(0, 8)
UICorner.Parent = Frame

local Title = Instance.new("TextLabel")
Title.Name = "BotTitle"
Title.Size = UDim2.new(1, 0, 0, 40)
Title.Position = UDim2.new(0, 0, 0, 0)
Title.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
Title.TextColor3 = Color3.fromRGB(255, 255, 255)
Title.Text = "🤖 GAG Delivery Bot"
Title.TextScaled = true
Title.Font = Enum.Font.GothamBold
Title.Parent = Frame

local UICorner2 = Instance.new("UICorner")
UICorner2.CornerRadius = UDim.new(0, 8)
UICorner2.Parent = Title

local StatusLabel = Instance.new("TextLabel")
StatusLabel.Name = "StatusLabel"
StatusLabel.Size = UDim2.new(1, -20, 0, 30)
StatusLabel.Position = UDim2.new(0, 10, 0, 50)
StatusLabel.BackgroundTransparency = 1
StatusLabel.TextColor3 = Color3.fromRGB(0, 255, 0)
StatusLabel.Text = "Статус: Ожидание заказов..."
StatusLabel.TextScaled = true
StatusLabel.Font = Enum.Font.Gotham
StatusLabel.Parent = Frame

local LogFrame = Instance.new("ScrollingFrame")
LogFrame.Name = "LogFrame"
LogFrame.Size = UDim2.new(1, -20, 1, -100)
LogFrame.Position = UDim2.new(0, 10, 0, 90)
LogFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
LogFrame.BorderSizePixel = 0
LogFrame.ScrollBarThickness = 6
LogFrame.Parent = Frame

local UICorner3 = Instance.new("UICorner")
UICorner3.CornerRadius = UDim.new(0, 6)
UICorner3.Parent = LogFrame

local UIListLayout = Instance.new("UIListLayout")
UIListLayout.Parent = LogFrame
UIListLayout.Padding = UDim.new(0, 2)
UIListLayout.SortOrder = Enum.SortOrder.LayoutOrder

-- Переменные
local PetGiftingService = ReplicatedStorage:WaitForChild("GameEvents"):WaitForChild("PetGiftingService")
local AcceptPetGift = ReplicatedStorage:WaitForChild("GameEvents"):WaitForChild("AcceptPetGift")
local GiftPet = ReplicatedStorage:WaitForChild("GameEvents"):WaitForChild("GiftPet")

-- Функция для автоматического определения имени бота
local function GetBotUsername()
    if getgenv().BotConfig.BotUsername == "" then
        local username = LocalPlayer.Name
        getgenv().BotConfig.BotUsername = username
        AddBotMessage("Имя бота определено автоматически: " .. username, "success")
    end
    return getgenv().BotConfig.BotUsername
end

-- Функция для добавления сообщений в GUI
local function AddBotMessage(message, messageType)
    messageType = messageType or "info"
    
    local colors = {
        info = Color3.fromRGB(255, 255, 255),
        success = Color3.fromRGB(0, 255, 0),
        warning = Color3.fromRGB(255, 255, 0),
        error = Color3.fromRGB(255, 0, 0)
    }
    
    local TextLabel = Instance.new("TextLabel")
    TextLabel.Size = UDim2.new(1, 0, 0, 20)
    TextLabel.BackgroundTransparency = 1
    TextLabel.TextColor3 = colors[messageType] or colors.info
    TextLabel.Text = "[" .. os.date("%H:%M:%S") .. "] " .. message
    TextLabel.TextScaled = true
    TextLabel.Font = Enum.Font.Gotham
    TextLabel.TextXAlignment = Enum.TextXAlignment.Left
    TextLabel.Parent = LogFrame
    
    -- Ограничиваем количество сообщений
    local children = LogFrame:GetChildren()
    if #children > 50 then
        children[1]:Destroy()
    end
    
    -- Автоматическая прокрутка вниз
    LogFrame.CanvasPosition = Vector2.new(0, LogFrame.CanvasSize.Y.Offset)
end

-- Функция для HTTP запросов
local function MakeHttpRequest(url, method, data)
    -- Пробуем разные варианты HTTP запросов
    local request = http_request or syn.request or request or HttpService.RequestAsync
    
    -- Отладочная информация о доступных методах
    if http_request then
        AddBotMessage("Используется http_request", "info")
    elseif syn and syn.request then
        AddBotMessage("Используется syn.request", "info")
    elseif request then
        AddBotMessage("Используется request", "info")
    elseif HttpService.RequestAsync then
        AddBotMessage("Используется HttpService.RequestAsync", "info")
    else
        AddBotMessage("Нет доступных методов HTTP запросов", "error")
        return nil
    end
    
    local success, result = pcall(function()
        if method == "GET" then
            if request == HttpService.RequestAsync then
                -- Используем HttpService.RequestAsync как fallback
                local response = request(HttpService, {
                    Url = url,
                    Method = "GET"
                })
                return response.Body
            else
                -- Используем http_request или syn.request
                local response = request({
                    Url = url,
                    Method = "GET"
                })
                return response.Body
            end
        elseif method == "POST" then
            if request == HttpService.RequestAsync then
                -- Используем HttpService.RequestAsync как fallback
                local response = request(HttpService, {
                    Url = url,
                    Method = "POST",
                    Headers = {
                        ["Content-Type"] = "application/json"
                    },
                    Body = HttpService:JSONEncode(data)
                })
                return response.Body
            else
                -- Используем http_request или syn.request
                local response = request({
                    Url = url,
                    Method = "POST",
                    Headers = {
                        ["Content-Type"] = "application/json"
                    },
                    Body = HttpService:JSONEncode(data)
                })
                return response.Body
            end
        elseif method == "PUT" then
            if request == HttpService.RequestAsync then
                -- Используем HttpService.RequestAsync как fallback
                local response = request(HttpService, {
                    Url = url,
                    Method = "PUT",
                    Headers = {
                        ["Content-Type"] = "application/json"
                    },
                    Body = HttpService:JSONEncode(data)
                })
                return response.Body
            else
                -- Используем http_request или syn.request
                local response = request({
                    Url = url,
                    Method = "PUT",
                    Headers = {
                        ["Content-Type"] = "application/json"
                    },
                    Body = HttpService:JSONEncode(data)
                })
                return response.Body
            end
        elseif method == "DELETE" then
            if request == HttpService.RequestAsync then
                -- Используем HttpService.RequestAsync как fallback
                local response = request(HttpService, {
                    Url = url,
                    Method = "DELETE"
                })
                return response.Body
            else
                -- Используем http_request или syn.request
                local response = request({
                    Url = url,
                    Method = "DELETE"
                })
                return response.Body
            end
        end
    end)
    
    if success and result then
        local success2, decoded = pcall(function()
            return HttpService:JSONDecode(result)
        end)
        
        if success2 then
            return decoded
        else
            AddBotMessage("Ошибка декодирования JSON: " .. tostring(decoded), "error")
            return nil
        end
    else
        AddBotMessage("Ошибка HTTP запроса: " .. tostring(result), "error")
        return nil
    end
end

-- Функция для проверки доступности локального сервера
local function CheckLocalServer()
    local url = getgenv().BotConfig.BackendURL .. "/health"
    local response = MakeHttpRequest(url, "GET")
    
    if response and response.success then
        AddBotMessage("✅ Локальный сервер доступен", "success")
        return true
    else
        AddBotMessage("❌ Локальный сервер недоступен", "error")
        AddBotMessage("Убедитесь, что сервер запущен на http://localhost:3001", "warning")
        return false
    end
end

-- Функция для получения заказов для бота
local function GetBotOrders()
    -- Сначала проверяем доступность сервера
    if not CheckLocalServer() then
        return {}
    end
    
    local botUsername = GetBotUsername()
    local url = getgenv().BotConfig.BackendURL .. "/admin/orders"
    local response = MakeHttpRequest(url, "GET")
    
    if response and response.success then
        local botOrders = {}
        for _, order in pairs(response.orders) do
            if order.bot_username == botUsername and order.status == "pending" then
                table.insert(botOrders, order)
            end
        end
        return botOrders
    end
    
    return {}
end

-- Функция для обновления статуса бота на сервере
local function UpdateBotStatus(status, details)
    local botUsername = GetBotUsername()
    local url = getgenv().BotConfig.BackendURL .. "/bots/" .. botUsername .. "/status"
    local data = {
        status = status,
        current_server = game.JobId,
        is_online = true,
        last_activity = os.date("%Y-%m-%d %H:%M:%S"),
        details = details or ""
    }
    local response = MakeHttpRequest(url, "PUT", data)
    
    if response and response.success then
        AddBotMessage("Статус бота обновлен: " .. status, "success")
        return true
    else
        AddBotMessage("Ошибка обновления статуса бота", "error")
        return false
    end
end

-- Функция для обновления статуса заказа
local function UpdateOrderStatus(orderId, status)
    local url = getgenv().BotConfig.BackendURL .. "/orders/" .. orderId .. "/status"
    local data = { status = status }
    local response = MakeHttpRequest(url, "PUT", data)
    
    if response and response.success then
        AddBotMessage("Статус заказа " .. orderId .. " обновлен на: " .. status, "success")
        return true
    else
        AddBotMessage("Ошибка обновления статуса заказа: " .. orderId, "error")
        return false
    end
end

-- Функция для поиска игрока по имени
local function FindPlayerByUsername(username)
    for _, player in pairs(Players:GetPlayers()) do
        if player.Name == username then
            return player
        end
    end
    return nil
end

-- Функция для получения питомцев в инвентаре
local function GetPetsInInventory()
    local pets = {}
    local character = LocalPlayer.Character
    
    if not character then
        return pets
    end
    
    -- Ищем питомцев в персонаже (в руках)
    for _, item in pairs(character:GetChildren()) do
        if item:IsA("Tool") and item:GetAttribute("PET_UUID") then
            table.insert(pets, {
                Name = item.Name,
                UUID = item:GetAttribute("PET_UUID"),
                Tool = item
            })
        end
    end
    
    -- Ищем питомцев в рюкзаке
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if backpack then
        for _, item in pairs(backpack:GetChildren()) do
            if item:IsA("Tool") and item:GetAttribute("PET_UUID") then
                table.insert(pets, {
                    Name = item.Name,
                    UUID = item:GetAttribute("PET_UUID"),
                    Tool = item
                })
            end
        end
    end
    
    return pets
end

-- Функция для взятия питомца в руки
local function EquipPet(petData)
    if not petData or not petData.Tool then
        return false
    end
    
    local character = LocalPlayer.Character
    if not character then
        return false
    end
    
    -- Проверяем, не держим ли уже этот питомец
    local currentTool = character:FindFirstChildWhichIsA("Tool")
    if currentTool and currentTool == petData.Tool then
        return true
    end
    
    -- Берем питомца в руки
    if petData.Tool.Parent == LocalPlayer.Backpack then
        petData.Tool.Parent = character
        AddBotMessage("Взял в руки питомца: " .. petData.Name, "info")
    else
        AddBotMessage("Питомец уже в руках: " .. petData.Name, "info")
    end
    
    return true
end

-- Функция для отправки питомца
local function SendPet(petData, targetPlayer)
    if not petData or not targetPlayer then
        return false
    end
    
    -- Проверяем, есть ли питомец в инвентаре
    if not petData.Tool or not petData.Tool.Parent then
        AddBotMessage("Питомец не найден: " .. petData.Name, "error")
        return false
    end
    
    local args = {
        "GivePet",
        targetPlayer
    }
    
    PetGiftingService:FireServer(unpack(args))
    AddBotMessage("Отправил питомца: " .. petData.Name .. " игроку: " .. targetPlayer.Name, "success")
    
    -- Небольшая задержка для обработки сервером
    task.wait(0.5)
    
    return true
end

-- Функция для обработки заказа
local function ProcessOrder(order)
    AddBotMessage("Обрабатываю заказ: " .. order.id, "info")
    AddBotMessage("Покупатель: " .. order.username, "info")
    
    -- Ищем игрока в игре
    local targetPlayer = FindPlayerByUsername(order.username)
    if not targetPlayer then
        AddBotMessage("Игрок " .. order.username .. " не найден в игре", "warning")
        return false
    end
    
    AddBotMessage("Игрок найден: " .. targetPlayer.Name, "success")
    
    -- Парсим список питомцев из JSON
    local petsList = {}
    local success, parsedPets = pcall(function()
        return HttpService:JSONDecode(order.pets)
    end)
    
    if not success then
        AddBotMessage("Ошибка парсинга списка питомцев", "error")
        return false
    end
    
    petsList = parsedPets
    AddBotMessage("Количество видов питомцев для выдачи: " .. #petsList, "info")
    
    -- Получаем питомцев в инвентаре
    local availablePets = GetPetsInInventory()
    AddBotMessage("Доступно питомцев в инвентаре: " .. #availablePets, "info")
    
    local deliveredCount = 0
    local totalRequested = 0
    
    -- Обрабатываем каждый вид питомца
    for _, requestedPet in pairs(petsList) do
        local petName = requestedPet.name
        local requestedQuantity = requestedPet.quantity
        totalRequested = totalRequested + requestedQuantity
        
        AddBotMessage("Выдаю " .. requestedQuantity .. "x " .. petName, "info")
        
        -- Ищем нужных питомцев в инвентаре
        local foundPets = {}
        for _, availablePet in pairs(availablePets) do
            if availablePet.Name == petName then
                table.insert(foundPets, availablePet)
            end
        end
        
        if #foundPets < requestedQuantity then
            AddBotMessage("Недостаточно питомцев " .. petName .. " (нужно: " .. requestedQuantity .. ", есть: " .. #foundPets .. ")", "error")
            continue
        end
        
        -- Выдаем питомцев
        for i = 1, requestedQuantity do
            if i <= #foundPets then
                local petData = foundPets[i]
                
                -- Берем питомца в руки
                if EquipPet(petData) then
                    task.wait(0.5)
                    
                    -- Отправляем питомца
                    if SendPet(petData, targetPlayer) then
                        deliveredCount = deliveredCount + 1
                        AddBotMessage("Успешно выдал " .. petName .. " (" .. i .. "/" .. requestedQuantity .. ")", "success")
                        
                        -- Удаляем питомца из списка доступных
                        for j, availablePet in pairs(availablePets) do
                            if availablePet.UUID == petData.UUID then
                                table.remove(availablePets, j)
                                break
                            end
                        end
                        
                        task.wait(1) -- Задержка между отправками
                    else
                        AddBotMessage("Ошибка отправки питомца: " .. petName, "error")
                    end
                else
                    AddBotMessage("Ошибка взятия питомца в руки: " .. petName, "error")
                end
            end
        end
    end
    
    AddBotMessage("Выдано питомцев: " .. deliveredCount .. "/" .. totalRequested, "info")
    
    if deliveredCount > 0 then
        AddBotMessage("Заказ выполнен успешно!", "success")
        UpdateOrderStatus(order.id, "completed")
        return true
    else
        AddBotMessage("Не удалось выдать ни одного питомца", "error")
        UpdateOrderStatus(order.id, "failed")
        return false
    end
end

-- Функция для выхода с сервера
local function LeaveServer()
    AddBotMessage("Покидаю сервер...", "info")
    
    local placeId = 126884695634066 -- ID игры GAG
    
    local success, error = pcall(function()
        TeleportService:Teleport(placeId)
    end)
    
    if success then
        AddBotMessage("Переход на новый сервер запущен...", "success")
    else
        AddBotMessage("Ошибка перехода: " .. tostring(error), "error")
    end
end

-- Основной цикл бота для локального сервера
local function BotMainLoop()
    AddBotMessage("🤖 Бот запущен и готов к работе", "success")
    AddBotMessage("Имя бота: " .. GetBotUsername(), "info")
    AddBotMessage("Локальный сервер: " .. getgenv().BotConfig.BackendURL, "info")
    AddBotMessage("Проверка заказов каждые " .. getgenv().BotConfig.CheckInterval .. " секунд", "info")
    AddBotMessage("Тестовый режим: " .. (getgenv().BotConfig.TestMode and "Включен" or "Выключен"), "info")
    
    -- Обновляем статус бота при запуске
    UpdateBotStatus("available", "Бот запущен и готов к работе")
    
    while true do
        task.wait(getgenv().BotConfig.CheckInterval)
        
        -- Обновляем статус
        StatusLabel.Text = "Статус: Проверка заказов..."
        UpdateBotStatus("checking", "Проверка новых заказов")
        
        -- Получаем заказы для бота
        local orders = GetBotOrders()
        
        if #orders > 0 then
            AddBotMessage("Найдено заказов: " .. #orders, "info")
            UpdateBotStatus("processing", "Обработка " .. #orders .. " заказов")
            
            for _, order in pairs(orders) do
                AddBotMessage("Обрабатываю заказ: " .. order.id, "info")
                StatusLabel.Text = "Статус: Обработка заказа..."
                UpdateBotStatus("delivering", "Выдача заказа " .. order.id)
                
                -- Обновляем статус заказа на "processing"
                UpdateOrderStatus(order.id, "processing")
                
                -- Обрабатываем заказ
                local success = ProcessOrder(order)
                
                if success then
                    AddBotMessage("Заказ " .. order.id .. " выполнен успешно!", "success")
                    UpdateBotStatus("completed", "Заказ " .. order.id .. " выполнен")
                    
                    -- Ждем немного после успешной выдачи
                    task.wait(getgenv().BotConfig.WaitTimeAfterDelivery)
                    
                    -- Покидаем сервер если включено
                    if getgenv().BotConfig.AutoLeaveAfterDelivery then
                        UpdateBotStatus("leaving", "Покидание сервера после выдачи")
                        LeaveServer()
                        return -- Выходим из цикла, так как переходим на новый сервер
                    end
                else
                    AddBotMessage("Заказ " .. order.id .. " не выполнен", "error")
                    UpdateBotStatus("failed", "Ошибка выполнения заказа " .. order.id)
                end
            end
        else
            AddBotMessage("Новых заказов не найдено", "info")
            UpdateBotStatus("available", "Ожидание новых заказов")
        end
        
        StatusLabel.Text = "Статус: Ожидание заказов..."
    end
end

-- Обработчик входящих подарков (для отладки)
GiftPet.OnClientEvent:Connect(function(giftId, petName, senderName)
    AddBotMessage("Получен подарок от: " .. senderName .. " Питомец: " .. petName, "info")
end)

-- Запуск основного цикла
task.spawn(BotMainLoop)

-- Команды для управления ботом
local function CreateBotCommands()
    local function ShowBotStatus()
        AddBotMessage("=== Статус бота ===", "info")
        AddBotMessage("Имя: " .. GetBotUsername(), "info")
        AddBotMessage("Backend URL: " .. getgenv().BotConfig.BackendURL, "info")
        AddBotMessage("Интервал проверки: " .. getgenv().BotConfig.CheckInterval .. " сек", "info")
        AddBotMessage("Автовыход: " .. (getgenv().BotConfig.AutoLeaveAfterDelivery and "Включен" or "Выключен"), "info")
        AddBotMessage("Тестовый режим: " .. (getgenv().BotConfig.TestMode and "Включен" or "Выключен"), "info")
        AddBotMessage("==================", "info")
    end
    
    local function CheckOrders()
        AddBotMessage("Проверяю заказы вручную...", "info")
        local orders = GetBotOrders()
        AddBotMessage("Найдено заказов: " .. #orders, "info")
        
        for i, order in pairs(orders) do
            AddBotMessage(i .. ". ID: " .. order.id .. " Покупатель: " .. order.username .. " Статус: " .. order.status, "info")
        end
    end
    
    local function LeaveServerNow()
        AddBotMessage("Принудительный выход с сервера...", "warning")
        LeaveServer()
    end
    
    local function TestBackendConnection()
        AddBotMessage("Тестирую подключение к локальному серверу...", "info")
        local url = getgenv().BotConfig.BackendURL .. "/health"
        local response = MakeHttpRequest(url, "GET")
        
        if response and response.success then
            AddBotMessage("✅ Подключение к локальному серверу успешно", "success")
        else
            AddBotMessage("❌ Ошибка подключения к локальному серверу", "error")
            AddBotMessage("Убедитесь, что сервер запущен: npm start в папке backend", "warning")
        end
    end
    
    local function RestartLocalServer()
        AddBotMessage("Перезапуск локального сервера...", "info")
        AddBotMessage("Выполните в терминале: cd backend && npm start", "warning")
        TestBackendConnection()
    end
    
    local function ShowLocalServerInfo()
        AddBotMessage("=== Информация о локальном сервере ===", "info")
        AddBotMessage("URL: " .. getgenv().BotConfig.BackendURL, "info")
        AddBotMessage("Frontend: http://localhost:3001", "info")
        AddBotMessage("API: " .. getgenv().BotConfig.BackendURL, "info")
        AddBotMessage("Для запуска: cd backend && npm start", "info")
        AddBotMessage("=====================================", "info")
    end
    
    -- Глобальные команды
    _G.ShowBotStatus = ShowBotStatus
    _G.CheckOrders = CheckOrders
    _G.LeaveServerNow = LeaveServerNow
    _G.TestBackendConnection = TestBackendConnection
    _G.RestartLocalServer = RestartLocalServer
    _G.ShowLocalServerInfo = ShowLocalServerInfo
    
    AddBotMessage("=== Команды бота ===", "info")
    AddBotMessage("ShowBotStatus() - показать статус бота", "info")
    AddBotMessage("CheckOrders() - проверить заказы вручную", "info")
    AddBotMessage("LeaveServerNow() - принудительно покинуть сервер", "info")
    AddBotMessage("TestBackendConnection() - тест подключения к локальному серверу", "info")
    AddBotMessage("RestartLocalServer() - инструкции по перезапуску сервера", "info")
    AddBotMessage("ShowLocalServerInfo() - информация о локальном сервере", "info")
    AddBotMessage("====================", "info")
    
    -- Показываем статус при запуске
    ShowBotStatus()
    TestBackendConnection()
end

CreateBotCommands() 
