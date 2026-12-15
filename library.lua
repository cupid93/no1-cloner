--[[
    Visual Command UI Library  |  v2  (modern rewrite)

    Same public API as v1:
        Library:CreateWindow({ Name, IntroText, IntroIcon, IntroBlur, IntroBlurIntensity, Theme, Position, Draggable, Prefix })
        Window:AddCommand(Name, {Arguments}, Description, Callback(Args, Player))
        Window:CreateNotification(Title, Text, Duration [, Kind])   -- Kind: 'info' | 'success' | 'warn' | 'error'
        Window:ChangeTheme(NameOrTable)   Window:AddTheme(Name, Table)   Window:GetThemes(NamesOnly)
        Window:ChangePrefix(Key)

    New in v2:
        Window:Open() / :Close() / :Toggle() / :Destroy() / :RemoveCommand(Name)
        Fuzzy search, arrow-key navigation, TAB autocomplete, ESC to close, click-to-run
        Toast notifications with progress bar, animated gradient border, soft shadows
]]

-- // Services
local CoreGui = game:GetService('CoreGui')
local TweenService = game:GetService('TweenService')
local UserInputService = game:GetService('UserInputService')
local TextService = game:GetService('TextService')
local Players = game:GetService('Players')
local RunService = game:GetService('RunService')
local Lighting = game:GetService('Lighting')

-- // Constants
local UI_NAME = 'Visual Command UI Library | .gg/puxxCphTnK'

local WIDTH = 560
local PILL_W, PILL_H = 220, 36
local MARGIN = 24
local INPUT_H, DIV_H, FOOT_H = 54, 1, 30
local ROW_H, ROW_PAD, MAX_ROWS = 46, 2, 7

-- // State
local Library = {}
local Utility = {}
local Commands = {}
local Connections = {}
local Bindings = {}

-- // Themes (old keys kept, so custom themes from v1 still work)
Library.Themes = {
    ['dark'] = {
        BackgroundColor = Color3.fromRGB(17, 17, 21),
        SecondaryColor = Color3.fromRGB(30, 30, 37),
        AccentColor = Color3.fromRGB(99, 102, 241),
        PrimaryTextColor = Color3.fromRGB(240, 240, 245),
        SecondaryTextColor = Color3.fromRGB(135, 135, 150)
    },
    ['light'] = {
        BackgroundColor = Color3.fromRGB(250, 250, 252),
        SecondaryColor = Color3.fromRGB(231, 232, 238),
        AccentColor = Color3.fromRGB(79, 70, 229),
        PrimaryTextColor = Color3.fromRGB(20, 20, 28),
        SecondaryTextColor = Color3.fromRGB(100, 100, 115)
    },
    ['midnight'] = {
        BackgroundColor = Color3.fromRGB(10, 10, 16),
        SecondaryColor = Color3.fromRGB(22, 22, 34),
        AccentColor = Color3.fromRGB(139, 92, 246),
        PrimaryTextColor = Color3.fromRGB(245, 243, 255),
        SecondaryTextColor = Color3.fromRGB(128, 124, 160)
    },
    ['ocean'] = {
        BackgroundColor = Color3.fromRGB(12, 18, 26),
        SecondaryColor = Color3.fromRGB(22, 34, 48),
        AccentColor = Color3.fromRGB(56, 189, 248),
        PrimaryTextColor = Color3.fromRGB(235, 245, 255),
        SecondaryTextColor = Color3.fromRGB(120, 145, 170)
    },
    ['emerald'] = {
        BackgroundColor = Color3.fromRGB(11, 18, 16),
        SecondaryColor = Color3.fromRGB(22, 36, 31),
        AccentColor = Color3.fromRGB(52, 211, 153),
        PrimaryTextColor = Color3.fromRGB(236, 253, 245),
        SecondaryTextColor = Color3.fromRGB(120, 155, 140)
    },
    ['rose'] = {
        BackgroundColor = Color3.fromRGB(20, 14, 17),
        SecondaryColor = Color3.fromRGB(38, 25, 31),
        AccentColor = Color3.fromRGB(251, 85, 135),
        PrimaryTextColor = Color3.fromRGB(255, 240, 244),
        SecondaryTextColor = Color3.fromRGB(165, 125, 138)
    },
    ['discord'] = {
        BackgroundColor = Color3.fromRGB(54, 57, 63),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(150, 152, 160),
        AccentColor = Color3.fromRGB(88, 101, 242),
        SecondaryColor = Color3.fromRGB(47, 49, 54)
    },
    ['redandblack'] = {
        BackgroundColor = Color3.fromRGB(0, 0, 0),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(135, 135, 135),
        AccentColor = Color3.fromRGB(255, 0, 0),
        SecondaryColor = Color3.fromRGB(30, 30, 30)
    },
    ['nordicdark'] = {
        BackgroundColor = Color3.fromRGB(25, 30, 35),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(135, 135, 135),
        AccentColor = Color3.fromRGB(94, 129, 172),
        SecondaryColor = Color3.fromRGB(50, 55, 60)
    },
    ['nordiclight'] = {
        BackgroundColor = Color3.fromRGB(67, 75, 94),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(170, 175, 190),
        AccentColor = Color3.fromRGB(136, 192, 208),
        SecondaryColor = Color3.fromRGB(82, 87, 106)
    },
    ['purple'] = {
        BackgroundColor = Color3.fromRGB(30, 30, 45),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(135, 135, 160),
        AccentColor = Color3.fromRGB(150, 110, 255),
        SecondaryColor = Color3.fromRGB(60, 60, 80)
    },
    ['sentinel'] = {
        BackgroundColor = Color3.fromRGB(30, 30, 30),
        PrimaryTextColor = Color3.fromRGB(130, 190, 130),
        SecondaryTextColor = Color3.fromRGB(230, 35, 70),
        AccentColor = Color3.fromRGB(130, 190, 130),
        SecondaryColor = Color3.fromRGB(35, 35, 35)
    },
    ['synapsex'] = {
        BackgroundColor = Color3.fromRGB(50, 50, 50),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(125, 125, 125),
        AccentColor = Color3.fromRGB(110, 110, 110),
        SecondaryColor = Color3.fromRGB(65, 65, 65)
    },
    ['krnl'] = {
        BackgroundColor = Color3.fromRGB(40, 40, 40),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(125, 125, 125),
        AccentColor = Color3.fromRGB(255, 120, 60),
        SecondaryColor = Color3.fromRGB(55, 55, 55)
    },
    ['scriptware'] = {
        BackgroundColor = Color3.fromRGB(30, 30, 30),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(140, 140, 140),
        AccentColor = Color3.fromRGB(0, 125, 255),
        SecondaryColor = Color3.fromRGB(45, 45, 45)
    },
    ['kiriot'] = {
        BackgroundColor = Color3.fromRGB(35, 35, 35),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(135, 135, 135),
        AccentColor = Color3.fromRGB(255, 170, 60),
        SecondaryColor = Color3.fromRGB(50, 50, 50)
    }
}

Library.Status = {
    success = Color3.fromRGB(74, 222, 128),
    warn = Color3.fromRGB(251, 191, 36),
    error = Color3.fromRGB(248, 83, 94)
}

local ThemeKeys = { 'BackgroundColor', 'SecondaryColor', 'AccentColor', 'PrimaryTextColor', 'SecondaryTextColor' }

local function ResolveTheme(Theme)
    if type(Theme) == 'string' then
        Theme = Library.Themes[Theme:lower()]
    end

    if type(Theme) ~= 'table' then
        Theme = Library.Themes.dark
    end

    local Resolved = {}

    for _, Key in next, ThemeKeys do
        Resolved[Key] = Theme[Key] or Library.Themes.dark[Key]
    end

    return Resolved
end

Library.Theme = ResolveTheme('dark')
Library.Prefix = nil

-- // Utility Functions
do
    function Utility:Log(Type, Message)
        Type = Type:lower()

        if Type == 'error' then
            error('[ Visual ] Error: ' .. Message)
        elseif Type == 'log' then
            print('[ Visual ] ' .. Message)
        elseif Type == 'warn' then
            warn('[ Visual ] Warning: ' .. Message)
        end
    end

    function Utility:Tween(Object, Properties, Duration, Style, Direction)
        local Info = TweenInfo.new(Duration or 0.25, Style or Enum.EasingStyle.Quint, Direction or Enum.EasingDirection.Out)
        local Tween = TweenService:Create(Object, Info, Properties)

        Tween:Play()

        return Tween
    end

    function Utility:Create(ClassName, Properties, Children)
        local Object = Instance.new(ClassName)
        local Parent

        for Key, Value in next, Properties or {} do
            if Key == 'Parent' then
                Parent = Value
            else
                Object[Key] = Value
            end
        end

        for _, Child in next, Children or {} do
            Child.Parent = Object
        end

        Object.Parent = Parent

        return Object
    end

    function Utility:Connect(Signal, Callback)
        local Connection = Signal:Connect(Callback)

        table.insert(Connections, Connection)

        return Connection
    end

    function Utility:Lighten(Color, Amount)
        local H, S, V = Color:ToHSV()

        return Color3.fromHSV(H, S, math.clamp(V + (Amount or 0.1), 0, 1))
    end

    function Utility:Darken(Color, Amount)
        local H, S, V = Color:ToHSV()

        return Color3.fromHSV(H, S, math.clamp(V - (Amount or 0.25), 0, 1))
    end

    function Utility:StringToKeyCode(String)
        if typeof(String) == 'EnumItem' then
            return String
        end

        if type(String) ~= 'string' or String == '' then
            return nil
        end

        local Byte = string.byte(String:lower())

        for _, KeyCode in next, Enum.KeyCode:GetEnumItems() do
            if KeyCode.Value == Byte then
                return KeyCode
            end
        end

        local Success, Result = pcall(function()
            return Enum.KeyCode[String]
        end)

        if Success then
            return Result
        end
    end

    function Utility:KeyCodeToString(KeyCode)
        if not KeyCode then
            return ''
        end

        local Success, Result = pcall(function()
            return UserInputService:GetStringForKeyCode(KeyCode)
        end)

        if Success and Result and Result ~= '' then
            return Result
        end

        return KeyCode.Name
    end

    -- Case-insensitive property lookup (Name / name / NAME all work)
    function Utility:GetProperty(Properties, Name)
        Name = Name:lower()

        for Key, Value in next, Properties do
            if type(Key) == 'string' and Key:lower() == Name then
                return Value
            end
        end
    end

    function Utility:GetUIParent()
        if gethui then
            local Success, Result = pcall(gethui)

            if Success and Result then
                return Result
            end
        end

        return CoreGui
    end

    function Utility:Destroy(Instant)
        for _, Connection in next, Connections do
            pcall(function()
                Connection:Disconnect()
            end)
        end

        table.clear(Connections)
        table.clear(Bindings)

        local Parents = { CoreGui }

        if gethui then
            local Success, Result = pcall(gethui)

            if Success and Result and Result ~= CoreGui then
                table.insert(Parents, Result)
            end
        end

        for _, Parent in next, Parents do
            for _, UI in next, Parent:GetChildren() do
                if UI.Name == UI_NAME then
                    local Root = UI:FindFirstChild('Root')

                    if Root and not Instant then
                        Utility:Tween(Root, { Size = UDim2.fromOffset(Root.AbsoluteSize.X, 0) }, 0.25)

                        local Shadow = Root:FindFirstChild('Shadow')

                        if Shadow then
                            Utility:Tween(Shadow, { ImageTransparency = 1 }, 0.25)
                        end

                        task.wait(0.28)
                    end

                    UI:Destroy()
                end
            end
        end

        local Blur = Lighting:FindFirstChild('VisualIntroBlur')

        if Blur then
            Blur:Destroy()
        end
    end
end

-- // Theme binding (replaces the old polling loops)
local function Bind(Object, Property, Key)
    table.insert(Bindings, { Object, Property, Key })

    Object[Property] = Library.Theme[Key]
end

local function BindCallback(Object, Callback)
    table.insert(Bindings, { Object, Callback })

    Callback(Library.Theme)
end

local function ApplyTheme(Animate)
    for Index = #Bindings, 1, -1 do
        local Binding = Bindings[Index]
        local Object = Binding[1]

        if not Object or not Object.Parent then
            table.remove(Bindings, Index)
        elseif type(Binding[2]) == 'function' then
            Binding[2](Library.Theme)
        else
            local Value = Library.Theme[Binding[3]]

            if Animate then
                Utility:Tween(Object, { [Binding[2]] = Value }, 0.3)
            else
                Object[Binding[2]] = Value
            end
        end
    end
end

-- // CreateWindow - Name, IntroText, IntroIcon, IntroBlur, IntroBlurIntensity, Theme, Position, Draggable, Prefix
function Library:CreateWindow(Properties)
    Properties = Properties or {}

    -- // Properties
    local Name = Utility:GetProperty(Properties, 'Name') or 'Visual Command UI Library'
    local IntroText = Utility:GetProperty(Properties, 'IntroText') or Name
    local IntroIcon = Utility:GetProperty(Properties, 'IntroIcon') or 'rbxassetid://10618644218'
    local IntroBlur = Utility:GetProperty(Properties, 'IntroBlur') or false
    local IntroBlurIntensity = Utility:GetProperty(Properties, 'IntroBlurIntensity') or 15
    local Theme = Utility:GetProperty(Properties, 'Theme') or 'dark'
    local Position = tostring(Utility:GetProperty(Properties, 'Position') or 'top'):lower():gsub('%s', '')
    local Draggable = Utility:GetProperty(Properties, 'Draggable') or false
    local Prefix = Utility:StringToKeyCode(Utility:GetProperty(Properties, 'Prefix')) or Utility:StringToKeyCode(';')

    -- // Library Properties
    Library.Prefix = Prefix

    if type(Theme) == 'table' then
        Library.Themes['custom'] = Theme
    end

    Library.Theme = ResolveTheme(Theme)

    -- // Reset previous window
    Utility:Destroy(true)
    Commands = {}

    -- // Placement
    local Anchors = {
        top = { Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, MARGIN) },
        topleft = { Vector2.new(0, 0), UDim2.new(0, MARGIN, 0, MARGIN) },
        topright = { Vector2.new(1, 0), UDim2.new(1, -MARGIN, 0, MARGIN) },
        bottom = { Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -MARGIN) },
        bottomleft = { Vector2.new(0, 1), UDim2.new(0, MARGIN, 1, -MARGIN) },
        bottomright = { Vector2.new(1, 1), UDim2.new(1, -MARGIN, 1, -MARGIN) }
    }

    local Anchor = Anchors[Position] or Anchors.top
    local IsBottom = string.find(Position, 'bottom') ~= nil

    local Create = function(...)
        return Utility:Create(...)
    end

    -- // Root GUI
    local Container = Create('ScreenGui', {
        Name = UI_NAME,
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 999,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        Parent = Utility:GetUIParent()
    })

    local Root = Create('Frame', {
        Name = 'Root',
        Parent = Container,
        BackgroundTransparency = 1,
        AnchorPoint = Anchor[1],
        Position = Anchor[2],
        Size = UDim2.fromOffset(0, 0)
    })

    local Shadow = Create('ImageLabel', {
        Name = 'Shadow',
        Parent = Root,
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 8),
        Size = UDim2.new(1, 64, 1, 64),
        Image = 'rbxassetid://6014261993',
        ImageColor3 = Color3.new(0, 0, 0),
        ImageTransparency = 1,
        ScaleType = Enum.ScaleType.Slice,
        SliceCenter = Rect.new(49, 49, 450, 450)
    })

    local Main = Create('Frame', {
        Name = 'Main',
        Parent = Root,
        BorderSizePixel = 0,
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        Size = UDim2.fromScale(1, 1)
    }, {
        Create('UICorner', { CornerRadius = UDim.new(0, 12), Name = 'MainCorner' })
    })

    Bind(Main, 'BackgroundColor3', 'BackgroundColor')

    local MainStroke = Create('UIStroke', {
        Name = 'MainStroke',
        Parent = Main,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Color = Color3.new(1, 1, 1),
        Thickness = 1.5,
        Transparency = 1
    })

    local StrokeGradient = Create('UIGradient', {
        Parent = MainStroke,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.1),
            NumberSequenceKeypoint.new(0.5, 0.88),
            NumberSequenceKeypoint.new(1, 0.1)
        })
    })

    BindCallback(StrokeGradient, function(ActiveTheme)
        StrokeGradient.Color = ColorSequence.new(ActiveTheme.AccentColor)
    end)

    -- // Collapsed pill
    local Pill = Create('CanvasGroup', {
        Name = 'Pill',
        Parent = Main,
        BackgroundTransparency = 1,
        GroupTransparency = 1,
        Size = UDim2.fromScale(1, 1)
    }, {
        Create('UICorner', { CornerRadius = UDim.new(0, 12) })
    })

    local Dot = Create('Frame', {
        Name = 'Dot',
        Parent = Pill,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 14, 0.5, 0),
        Size = UDim2.fromOffset(8, 8)
    }, {
        Create('UICorner', { CornerRadius = UDim.new(1, 0) })
    })

    Bind(Dot, 'BackgroundColor3', 'AccentColor')

    local PillTitle = Create('TextLabel', {
        Name = 'Title',
        Parent = Pill,
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 32, 0, 0),
        Size = UDim2.new(1, -78, 1, 0),
        Font = Enum.Font.GothamMedium,
        Text = Name,
        TextSize = 13,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextXAlignment = Enum.TextXAlignment.Left
    })

    Bind(PillTitle, 'TextColor3', 'PrimaryTextColor')

    local KeyChip = Create('TextLabel', {
        Name = 'KeyChip',
        Parent = Pill,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(0, 20),
        AutomaticSize = Enum.AutomaticSize.X,
        Font = Enum.Font.GothamMedium,
        Text = Utility:KeyCodeToString(Library.Prefix),
        TextSize = 12,
        BorderSizePixel = 0
    }, {
        Create('UICorner', { CornerRadius = UDim.new(0, 5) }),
        Create('UIPadding', { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) })
    })

    Bind(KeyChip, 'BackgroundColor3', 'SecondaryColor')
    Bind(KeyChip, 'TextColor3', 'SecondaryTextColor')

    local PillButton = Create('TextButton', {
        Name = 'PillButton',
        Parent = Pill,
        BackgroundTransparency = 1,
        Text = '',
        Size = UDim2.fromScale(1, 1),
        ZIndex = 5
    })

    -- // Palette (expanded)
    local Palette = Create('CanvasGroup', {
        Name = 'Palette',
        Parent = Main,
        BackgroundTransparency = 1,
        GroupTransparency = 1,
        Visible = false,
        Size = UDim2.fromScale(1, 1)
    }, {
        Create('UICorner', { CornerRadius = UDim.new(0, 12) }),
        Create('UIListLayout', {
            SortOrder = Enum.SortOrder.LayoutOrder,
            FillDirection = Enum.FillDirection.Vertical
        })
    })

    local InputBar = Create('Frame', {
        Name = 'InputBar',
        Parent = Palette,
        BackgroundTransparency = 1,
        LayoutOrder = IsBottom and 3 or 1,
        Size = UDim2.new(1, 0, 0, INPUT_H)
    })

    local Prompt = Create('TextButton', {
        Name = 'Prompt',
        Parent = InputBar,
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.new(0, 44, 1, 0),
        Font = Enum.Font.GothamBold,
        Text = '>',
        TextSize = 18
    })

    Bind(Prompt, 'TextColor3', 'AccentColor')

    local CommandInput = Create('TextBox', {
        Name = 'CommandInput',
        Parent = InputBar,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ClearTextOnFocus = false,
        Position = UDim2.fromOffset(44, 0),
        Size = UDim2.new(1, -176, 1, 0),
        Font = Enum.Font.GothamMedium,
        PlaceholderText = 'Type a command...',
        Text = '',
        TextSize = 15,
        TextXAlignment = Enum.TextXAlignment.Left
    })

    Bind(CommandInput, 'TextColor3', 'PrimaryTextColor')
    Bind(CommandInput, 'PlaceholderColor3', 'SecondaryTextColor')

    local CountLabel = Create('TextLabel', {
        Name = 'Count',
        Parent = InputBar,
        BackgroundTransparency = 1,
        Position = UDim2.new(1, -128, 0, 0),
        Size = UDim2.new(0, 84, 1, 0),
        Font = Enum.Font.Gotham,
        Text = '',
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Right
    })

    Bind(CountLabel, 'TextColor3', 'SecondaryTextColor')

    local CloseButton = Create('TextButton', {
        Name = 'CloseButton',
        Parent = InputBar,
        AutoButtonColor = false,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -12, 0.5, 0),
        Size = UDim2.fromOffset(28, 28),
        Font = Enum.Font.GothamMedium,
        Text = 'x',
        TextSize = 14,
        BorderSizePixel = 0
    }, {
        Create('UICorner', { CornerRadius = UDim.new(0, 8), Name = 'CloseButtonCorner' })
    })

    Bind(CloseButton, 'BackgroundColor3', 'SecondaryColor')
    Bind(CloseButton, 'TextColor3', 'SecondaryTextColor')

    local Divider = Create('Frame', {
        Name = 'Divider',
        Parent = Palette,
        BorderSizePixel = 0,
        BackgroundTransparency = 0.75,
        LayoutOrder = 2,
        Size = UDim2.new(1, 0, 0, DIV_H)
    })

    Bind(Divider, 'BackgroundColor3', 'AccentColor')

    local List = Create('ScrollingFrame', {
        Name = 'CommandsHolderScrolling',
        Parent = Palette,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        LayoutOrder = IsBottom and 1 or 3,
        Size = UDim2.new(1, 0, 0, 60),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 3,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ElasticBehavior = Enum.ElasticBehavior.Never
    }, {
        Create('UIListLayout', {
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, ROW_PAD)
        }),
        Create('UIPadding', {
            PaddingTop = UDim.new(0, 6),
            PaddingBottom = UDim.new(0, 6),
            PaddingLeft = UDim.new(0, 8),
            PaddingRight = UDim.new(0, 8)
        })
    })

    Bind(List, 'ScrollBarImageColor3', 'AccentColor')

    local EmptyLabel = Create('TextLabel', {
        Name = 'Empty',
        Parent = List,
        BackgroundTransparency = 1,
        Visible = false,
        Size = UDim2.new(1, 0, 0, 48),
        Font = Enum.Font.Gotham,
        Text = 'No commands found',
        TextSize = 13
    })

    Bind(EmptyLabel, 'TextColor3', 'SecondaryTextColor')

    local Footer = Create('Frame', {
        Name = 'Footer',
        Parent = Palette,
        BorderSizePixel = 0,
        BackgroundTransparency = 0.55,
        LayoutOrder = 4,
        Size = UDim2.new(1, 0, 0, FOOT_H)
    })

    Bind(Footer, 'BackgroundColor3', 'SecondaryColor')

    local FooterText = Create('TextLabel', {
        Name = 'Hints',
        Parent = Footer,
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.new(1, -28, 1, 0),
        Font = Enum.Font.Gotham,
        Text = 'UP / DOWN  navigate     ENTER  run     TAB  complete     ESC  close',
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left
    })

    Bind(FooterText, 'TextColor3', 'SecondaryTextColor')

    -- // Notification holder
    local Toasts = Create('Frame', {
        Name = 'Notifications',
        Parent = Container,
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -MARGIN, 0, MARGIN),
        Size = UDim2.new(0, 320, 1, -MARGIN * 2)
    }, {
        Create('UIListLayout', {
            SortOrder = Enum.SortOrder.LayoutOrder,
            HorizontalAlignment = Enum.HorizontalAlignment.Right,
            VerticalAlignment = IsBottom and Enum.VerticalAlignment.Top or Enum.VerticalAlignment.Bottom,
            Padding = UDim.new(0, 8)
        })
    })

    -- // State
    local IsOpen = false
    local Hovering = false
    local DragMoved = false
    local LastKeyTime = 0
    local Selected = 1
    local Rows = {}
    local VisibleList = {}
    local ToastCount = 0

    -- // Notifications
    local function Notify(Title, Text, Duration, Kind)
        Title = tostring(Title or 'Notification')
        Text = tostring(Text or '')
        Duration = tonumber(Duration) or 5

        task.spawn(function()
            local Color = Library.Status[tostring(Kind or ''):lower()] or Library.Theme.AccentColor
            local TextHeight = Text == '' and 0 or TextService:GetTextSize(Text, 13, Enum.Font.Gotham, Vector2.new(288, math.huge)).Y
            local Height = (Text == '' and 40 or 48 + TextHeight)

            ToastCount += 1

            local Wrapper = Create('Frame', {
                Name = 'Notification' .. ToastCount,
                Parent = Toasts,
                BackgroundTransparency = 1,
                LayoutOrder = ToastCount,
                Size = UDim2.new(1, 0, 0, Height)
            })

            local Slide = Create('Frame', {
                Name = 'Slide',
                Parent = Wrapper,
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 380, 0, 0),
                Size = UDim2.fromScale(1, 1)
            })

            Create('ImageLabel', {
                Name = 'Shadow',
                Parent = Slide,
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.5, 0, 0.5, 5),
                Size = UDim2.new(1, 44, 1, 44),
                Image = 'rbxassetid://6014261993',
                ImageColor3 = Color3.new(0, 0, 0),
                ImageTransparency = 0.6,
                ScaleType = Enum.ScaleType.Slice,
                SliceCenter = Rect.new(49, 49, 450, 450)
            })

            local Card = Create('Frame', {
                Name = 'Card',
                Parent = Slide,
                BackgroundColor3 = Library.Theme.BackgroundColor,
                BorderSizePixel = 0,
                ClipsDescendants = true,
                Size = UDim2.fromScale(1, 1)
            }, {
                Create('UICorner', { CornerRadius = UDim.new(0, 10) }),
                Create('UIStroke', {
                    Color = Library.Theme.AccentColor,
                    Transparency = 0.6,
                    Thickness = 1,
                    ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                })
            })

            Create('Frame', {
                Name = 'Strip',
                Parent = Card,
                BackgroundColor3 = Color,
                BorderSizePixel = 0,
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 8, 0.5, 0),
                Size = UDim2.new(0, 3, 1, -20)
            }, {
                Create('UICorner', { CornerRadius = UDim.new(1, 0) })
            })

            Create('TextLabel', {
                Name = 'Title',
                Parent = Card,
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(22, 10),
                Size = UDim2.new(1, -34, 0, 18),
                Font = Enum.Font.GothamMedium,
                Text = Title,
                TextColor3 = Library.Theme.PrimaryTextColor,
                TextSize = 14,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Left
            })

            if Text ~= '' then
                Create('TextLabel', {
                    Name = 'Text',
                    Parent = Card,
                    BackgroundTransparency = 1,
                    Position = UDim2.fromOffset(22, 30),
                    Size = UDim2.new(1, -34, 0, TextHeight),
                    Font = Enum.Font.Gotham,
                    Text = Text,
                    TextColor3 = Library.Theme.SecondaryTextColor,
                    TextSize = 13,
                    TextWrapped = true,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextYAlignment = Enum.TextYAlignment.Top
                })
            end

            local Progress = Create('Frame', {
                Name = 'Progress',
                Parent = Card,
                BackgroundColor3 = Color,
                BackgroundTransparency = 0.35,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 12, 1, -6),
                Size = UDim2.new(1, -24, 0, 2)
            }, {
                Create('UICorner', { CornerRadius = UDim.new(1, 0) })
            })

            local Dismissed = false

            local ClickArea = Create('TextButton', {
                Name = 'Dismiss',
                Parent = Card,
                BackgroundTransparency = 1,
                Text = '',
                Size = UDim2.fromScale(1, 1),
                ZIndex = 10
            })

            ClickArea.MouseButton1Click:Connect(function()
                Dismissed = true
            end)

            Utility:Tween(Slide, { Position = UDim2.new(0, 0, 0, 0) }, 0.4, Enum.EasingStyle.Back)
            Utility:Tween(Progress, { Size = UDim2.new(0, 0, 0, 2) }, Duration, Enum.EasingStyle.Linear)

            local Elapsed = 0

            while Elapsed < Duration and not Dismissed do
                Elapsed += task.wait(0.05)
            end

            Utility:Tween(Slide, { Position = UDim2.new(0, 380, 0, 0) }, 0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.In)

            task.wait(0.3)

            Utility:Tween(Wrapper, { Size = UDim2.new(1, 0, 0, 0) }, 0.2)

            task.wait(0.2)

            Wrapper:Destroy()
        end)
    end

    -- // Sizing
    local function ListHeight(Count)
        if Count == 0 then
            return 60
        end

        local RowCount = math.min(Count, MAX_ROWS)

        return RowCount * ROW_H + (RowCount - 1) * ROW_PAD + 12
    end

    local function Resize()
        if IsOpen then
            local Height = ListHeight(#VisibleList)

            Utility:Tween(List, { Size = UDim2.new(1, 0, 0, Height) }, 0.28)
            Utility:Tween(Root, { Size = UDim2.fromOffset(WIDTH, INPUT_H + DIV_H + Height + FOOT_H) }, 0.28)
        else
            Utility:Tween(Root, { Size = UDim2.fromOffset(PILL_W, PILL_H) }, 0.3)
        end
    end

    -- // Selection
    local function UpdateSelection(Instant)
        for _, Entry in next, Rows do
            local On = VisibleList[Selected] == Entry
            local Transparency = On and 0.85 or 1
            local BarSize = UDim2.fromOffset(3, On and 18 or 0)

            if Instant then
                Entry.Row.BackgroundTransparency = Transparency
                Entry.Bar.Size = BarSize
            else
                Utility:Tween(Entry.Row, { BackgroundTransparency = Transparency }, 0.15)
                Utility:Tween(Entry.Bar, { Size = BarSize }, 0.15)
            end
        end
    end

    local function ScrollToSelected()
        local Top = (Selected - 1) * (ROW_H + ROW_PAD)
        local Bottom = Top + ROW_H + 12
        local Window = ListHeight(#VisibleList)
        local Current = List.CanvasPosition.Y

        if Top < Current then
            List.CanvasPosition = Vector2.new(0, Top)
        elseif Bottom > Current + Window then
            List.CanvasPosition = Vector2.new(0, Bottom - Window)
        end
    end

    local function Select(Index, FromKeyboard)
        if #VisibleList == 0 then
            return
        end

        Selected = Index
        UpdateSelection(false)

        if FromKeyboard then
            LastKeyTime = os.clock()
            ScrollToSelected()
        end
    end

    -- // Filtering
    local function Refresh()
        local Query = CommandInput.Text:lower():match('^%s*(%S*)') or ''
        local Matches = {}

        for _, Entry in next, Rows do
            local CommandName = Entry.Command.Name
            local Score

            if Query == '' then
                Score = 5
            elseif CommandName == Query then
                Score = 0
            elseif CommandName:sub(1, #Query) == Query then
                Score = 1
            elseif CommandName:find(Query, 1, true) then
                Score = 2
            elseif Entry.Command.Description:lower():find(Query, 1, true) then
                Score = 3
            end

            Entry.Score = Score
            Entry.Row.Visible = Score ~= nil

            if Score then
                table.insert(Matches, Entry)
            end
        end

        table.sort(Matches, function(A, B)
            if A.Score ~= B.Score then
                return A.Score < B.Score
            end

            return A.Command.Name < B.Command.Name
        end)

        for Index, Entry in next, Matches do
            Entry.Index = Index
            Entry.Row.LayoutOrder = Index
        end

        VisibleList = Matches
        Selected = 1
        List.CanvasPosition = Vector2.new(0, 0)
        EmptyLabel.Visible = #Matches == 0

        local Total = 0

        for _ in next, Rows do
            Total += 1
        end

        CountLabel.Text = (Query == '' and Total or #Matches) .. ((Query == '' and Total or #Matches) == 1 and ' command' or ' commands')

        UpdateSelection(true)
        Resize()
    end

    -- // Open / Close
    local function Open()
        if IsOpen then
            return
        end

        IsOpen = true

        Palette.Visible = true
        CommandInput.Text = ''

        Refresh()

        Utility:Tween(Pill, { GroupTransparency = 1 }, 0.12)
        Utility:Tween(Palette, { GroupTransparency = 0 }, 0.25)

        task.delay(0.12, function()
            if IsOpen then
                Pill.Visible = false
            end
        end)

        task.defer(function()
            if IsOpen then
                CommandInput:CaptureFocus()
            end
        end)
    end

    local function Close()
        if not IsOpen then
            return
        end

        IsOpen = false

        CommandInput:ReleaseFocus()

        Pill.Visible = true

        Utility:Tween(Palette, { GroupTransparency = 1 }, 0.15)
        Utility:Tween(Pill, { GroupTransparency = 0 }, 0.3)

        Resize()

        task.delay(0.2, function()
            if not IsOpen then
                Palette.Visible = false
            end
        end)
    end

    -- // Execute
    local function Execute(Entry, Arguments)
        local Needed = #Entry.Arguments

        if #Arguments < Needed then
            local Missing = {}

            for Index = #Arguments + 1, Needed do
                table.insert(Missing, '{' .. tostring(Entry.Arguments[Index]) .. '}')
            end

            Notify('Missing arguments', Entry.Name .. ' needs ' .. table.concat(Missing, ' '), 4, 'error')

            return false
        end

        task.spawn(function()
            local Success, Result = pcall(Entry.Callback or function() end, Arguments, Players.LocalPlayer)

            if not Success then
                Notify('Command error', tostring(Result), 5, 'error')
            end
        end)

        return true
    end

    local function Submit()
        local Tokens = {}

        for Token in CommandInput.Text:gmatch('%S+') do
            table.insert(Tokens, Token)
        end

        if #Tokens == 0 then
            return
        end

        local Entry = Commands[Tokens[1]:lower()]

        if not Entry then
            local Pick = VisibleList[Selected]

            if Pick then
                Entry = Pick.Command
            end
        end

        if not Entry then
            Notify('Command not found', Tokens[1], 3, 'warn')

            return
        end

        table.remove(Tokens, 1)
        Execute(Entry, Tokens)
    end

    local function Autocomplete()
        local Pick = VisibleList[Selected]

        if Pick then
            CommandInput.Text = Pick.Command.Name .. (#Pick.Command.Arguments > 0 and ' ' or '')
            CommandInput.CursorPosition = #CommandInput.Text + 1
        end
    end

    -- // Dragging
    local function MakeDraggable(Handle)
        local Dragging = false
        local DragStart, StartPosition

        Utility:Connect(Handle.InputBegan, function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 or Input.UserInputType == Enum.UserInputType.Touch then
                Dragging = true
                DragMoved = false
                DragStart = Input.Position
                StartPosition = Root.Position

                local Connection

                Connection = Input.Changed:Connect(function()
                    if Input.UserInputState == Enum.UserInputState.End then
                        Dragging = false
                        Connection:Disconnect()
                    end
                end)
            end
        end)

        Utility:Connect(UserInputService.InputChanged, function(Input)
            if Dragging and (Input.UserInputType == Enum.UserInputType.MouseMovement or Input.UserInputType == Enum.UserInputType.Touch) then
                local Delta = Input.Position - DragStart

                if Delta.Magnitude > 4 then
                    DragMoved = true
                end

                Root.Position = UDim2.new(
                    StartPosition.X.Scale, StartPosition.X.Offset + Delta.X,
                    StartPosition.Y.Scale, StartPosition.Y.Offset + Delta.Y
                )
            end
        end)
    end

    if Draggable then
        MakeDraggable(PillButton)
        MakeDraggable(Prompt)
    end

    -- // Events
    Utility:Connect(PillButton.MouseButton1Click, function()
        if not DragMoved then
            Open()
        end
    end)

    Utility:Connect(Main.MouseEnter, function()
        Hovering = true
    end)

    Utility:Connect(Main.MouseLeave, function()
        Hovering = false
    end)

    Utility:Connect(CloseButton.MouseEnter, function()
        Utility:Tween(CloseButton, { TextColor3 = Library.Status.error }, 0.2)
    end)

    Utility:Connect(CloseButton.MouseLeave, function()
        Utility:Tween(CloseButton, { TextColor3 = Library.Theme.SecondaryTextColor }, 0.2)
    end)

    Utility:Connect(CloseButton.MouseButton1Click, function()
        Utility:Destroy(false)
    end)

    Utility:Connect(CommandInput:GetPropertyChangedSignal('Text'), function()
        local PrefixText = Utility:KeyCodeToString(Library.Prefix)
        local Text = CommandInput.Text

        -- Strip the prefix character that gets typed when the palette opens
        if IsOpen and #PrefixText == 1 and Text:sub(1, 1) == PrefixText then
            CommandInput.Text = Text:sub(2)

            return
        end

        Refresh()
    end)

    Utility:Connect(CommandInput.FocusLost, function(EnterPressed)
        if not IsOpen then
            return
        end

        if EnterPressed then
            Submit()
            Close()
        else
            task.delay(0.1, function()
                if IsOpen and not CommandInput:IsFocused() and not Hovering then
                    Close()
                end
            end)
        end
    end)

    Utility:Connect(UserInputService.InputBegan, function(Input, Processed)
        if IsOpen then
            local Count = #VisibleList

            if Input.KeyCode == Enum.KeyCode.Down and Count > 0 then
                Select(Selected % Count + 1, true)
            elseif Input.KeyCode == Enum.KeyCode.Up and Count > 0 then
                Select((Selected - 2) % Count + 1, true)
            elseif Input.KeyCode == Enum.KeyCode.Tab then
                Autocomplete()
            elseif Input.KeyCode == Enum.KeyCode.Escape then
                Close()
            end

            return
        end

        if not Processed and Library.Prefix and Input.KeyCode == Library.Prefix then
            Open()
        end
    end)

    Utility:Connect(RunService.RenderStepped, function(DeltaTime)
        StrokeGradient.Rotation = (StrokeGradient.Rotation + DeltaTime * 45) % 360
    end)

    -- // Window Functions
    local WindowFunctions = {}

    function WindowFunctions:Open()
        Open()
    end

    function WindowFunctions:Close()
        Close()
    end

    function WindowFunctions:Toggle()
        if IsOpen then
            Close()
        else
            Open()
        end
    end

    function WindowFunctions:Destroy()
        Utility:Destroy(false)
    end

    function WindowFunctions:ChangePrefix(NewPrefix)
        local KeyCode = Utility:StringToKeyCode(NewPrefix)

        if KeyCode then
            Library.Prefix = KeyCode
            KeyChip.Text = Utility:KeyCodeToString(KeyCode)
        end
    end

    function WindowFunctions:AddTheme(ThemeName, NewTheme)
        if Library.Themes[ThemeName:lower()] then
            Utility:Log('Error', 'A Theme Already Exists With The Name ' .. ThemeName)
        else
            Library.Themes[ThemeName:lower()] = NewTheme
        end
    end

    function WindowFunctions:GetThemes(Names)
        if Names then
            local Table = {}

            for Index in next, Library.Themes do
                table.insert(Table, Index)
            end

            return Table
        end

        return Library.Themes
    end

    function WindowFunctions:ChangeTheme(NewTheme)
        if type(NewTheme) == 'table' then
            Library.Themes['custom'] = NewTheme
            Library.Theme = ResolveTheme(NewTheme)
        elseif type(NewTheme) == 'string' then
            if Library.Themes[NewTheme:lower()] then
                Library.Theme = ResolveTheme(NewTheme)
            else
                Utility:Log('Error', 'Theme Doesn\'t exist: ' .. NewTheme)
            end
        else
            return
        end

        ApplyTheme(true)
    end

    function WindowFunctions:CreateNotification(Title, Text, Duration, Kind)
        Notify(Title, Text, Duration, Kind)
    end

    function WindowFunctions:RemoveCommand(CommandName)
        CommandName = tostring(CommandName):lower()

        local Entry = Rows[CommandName]

        if Entry then
            Entry.Row:Destroy()
            Rows[CommandName] = nil
            Commands[CommandName] = nil

            Refresh()
        end
    end

    function WindowFunctions:AddCommand(CommandName, Arguments, Description, Callback)
        CommandName = tostring(CommandName):lower()
        Arguments = Arguments or {}
        Description = tostring(Description or '')

        if Rows[CommandName] then
            Rows[CommandName].Row:Destroy()
            Rows[CommandName] = nil
        end

        local Command = {
            Name = CommandName,
            Arguments = Arguments,
            Description = Description,
            Callback = Callback
        }

        Commands[CommandName] = Command

        -- Row
        local Row = Create('Frame', {
            Name = CommandName .. 'CommandHolder',
            Parent = List,
            BorderSizePixel = 0,
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, ROW_H)
        }, {
            Create('UICorner', { CornerRadius = UDim.new(0, 8), Name = CommandName .. 'CommandsHolderCorner' })
        })

        Bind(Row, 'BackgroundColor3', 'AccentColor')

        local Bar = Create('Frame', {
            Name = 'SelectBar',
            Parent = Row,
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(3, 0)
        }, {
            Create('UICorner', { CornerRadius = UDim.new(1, 0) })
        })

        Bind(Bar, 'BackgroundColor3', 'AccentColor')

        local Line = Create('Frame', {
            Name = 'Line',
            Parent = Row,
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(14, 6),
            Size = UDim2.new(1, -24, 0, 18)
        }, {
            Create('UIListLayout', {
                FillDirection = Enum.FillDirection.Horizontal,
                VerticalAlignment = Enum.VerticalAlignment.Center,
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 8)
            })
        })

        local NameLabel = Create('TextLabel', {
            Name = 'CommandName',
            Parent = Line,
            BackgroundTransparency = 1,
            LayoutOrder = 0,
            AutomaticSize = Enum.AutomaticSize.X,
            Size = UDim2.fromOffset(0, 18),
            Font = Enum.Font.GothamMedium,
            Text = CommandName,
            TextSize = 14,
            TextXAlignment = Enum.TextXAlignment.Left
        })

        Bind(NameLabel, 'TextColor3', 'PrimaryTextColor')

        for Index, Argument in next, Arguments do
            local Chip = Create('TextLabel', {
                Name = 'Argument' .. Index,
                Parent = Line,
                BorderSizePixel = 0,
                LayoutOrder = Index,
                AutomaticSize = Enum.AutomaticSize.X,
                Size = UDim2.fromOffset(0, 16),
                Font = Enum.Font.Gotham,
                Text = tostring(Argument),
                TextSize = 11
            }, {
                Create('UICorner', { CornerRadius = UDim.new(0, 4) }),
                Create('UIPadding', { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) })
            })

            Bind(Chip, 'BackgroundColor3', 'SecondaryColor')
            Bind(Chip, 'TextColor3', 'SecondaryTextColor')
        end

        local DescriptionLabel = Create('TextLabel', {
            Name = 'Description',
            Parent = Row,
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(14, 26),
            Size = UDim2.new(1, -24, 0, 14),
            Font = Enum.Font.Gotham,
            Text = Description,
            TextSize = 12,
            TextTruncate = Enum.TextTruncate.AtEnd,
            TextXAlignment = Enum.TextXAlignment.Left
        })

        Bind(DescriptionLabel, 'TextColor3', 'SecondaryTextColor')

        local Button = Create('TextButton', {
            Name = CommandName .. 'Button',
            Parent = Row,
            BackgroundTransparency = 1,
            Text = '',
            Size = UDim2.fromScale(1, 1),
            ZIndex = 5
        })

        local Entry = { Command = Command, Row = Row, Bar = Bar }

        Rows[CommandName] = Entry

        Button.MouseEnter:Connect(function()
            if os.clock() - LastKeyTime > 0.25 and Entry.Index then
                Select(Entry.Index, false)
            end
        end)

        Button.MouseButton1Click:Connect(function()
            if #Command.Arguments > 0 then
                -- needs input: fill the box and let the user type the arguments
                CommandInput.Text = CommandName .. ' '
                CommandInput:CaptureFocus()
                CommandInput.CursorPosition = #CommandInput.Text + 1
            else
                Execute(Command, {})
                Close()
            end
        end)

        Refresh()
    end

    -- // Intro
    local function PlayIntro()
        local Blur

        if IntroBlur == true then
            Blur = Create('BlurEffect', { Name = 'VisualIntroBlur', Size = 0, Parent = Lighting })

            Utility:Tween(Blur, { Size = IntroBlurIntensity }, 0.6)
        end

        local SplashShadow = Create('ImageLabel', {
            Name = 'SplashShadow',
            Parent = Container,
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 10),
            Size = UDim2.fromOffset(364, 254),
            Image = 'rbxassetid://6014261993',
            ImageColor3 = Color3.new(0, 0, 0),
            ImageTransparency = 1,
            ScaleType = Enum.ScaleType.Slice,
            SliceCenter = Rect.new(49, 49, 450, 450)
        })

        local Splash = Create('CanvasGroup', {
            Name = 'Splash',
            Parent = Container,
            BackgroundColor3 = Library.Theme.BackgroundColor,
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(300, 190),
            GroupTransparency = 1
        }, {
            Create('UICorner', { CornerRadius = UDim.new(0, 16) }),
            Create('UIStroke', { Color = Library.Theme.AccentColor, Transparency = 0.5, Thickness = 1.5 })
        })

        local Scale = Create('UIScale', { Parent = Splash, Scale = 0.92 })

        Create('ImageLabel', {
            Name = 'IntroImage',
            Parent = Splash,
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, 26),
            Size = UDim2.fromOffset(64, 64),
            Image = IntroIcon,
            ScaleType = Enum.ScaleType.Fit
        })

        Create('TextLabel', {
            Name = 'IntroText',
            Parent = Splash,
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, 104),
            Size = UDim2.new(1, -40, 0, 24),
            Font = Enum.Font.GothamBold,
            Text = IntroText,
            TextColor3 = Library.Theme.PrimaryTextColor,
            TextSize = 18,
            TextTruncate = Enum.TextTruncate.AtEnd
        })

        local Track = Create('Frame', {
            Name = 'Track',
            Parent = Splash,
            BackgroundColor3 = Library.Theme.SecondaryColor,
            BorderSizePixel = 0,
            Position = UDim2.new(0, 40, 0, 150),
            Size = UDim2.new(1, -80, 0, 4)
        }, {
            Create('UICorner', { CornerRadius = UDim.new(1, 0) })
        })

        local Fill = Create('Frame', {
            Name = 'Fill',
            Parent = Track,
            BackgroundColor3 = Library.Theme.AccentColor,
            BorderSizePixel = 0,
            Size = UDim2.fromScale(0, 1)
        }, {
            Create('UICorner', { CornerRadius = UDim.new(1, 0) })
        })

        Utility:Tween(Splash, { GroupTransparency = 0 }, 0.35)
        Utility:Tween(SplashShadow, { ImageTransparency = 0.45 }, 0.35)
        Utility:Tween(Scale, { Scale = 1 }, 0.5, Enum.EasingStyle.Back)
        Utility:Tween(Fill, { Size = UDim2.fromScale(1, 1) }, 1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)

        task.wait(1.8)

        Utility:Tween(Splash, { GroupTransparency = 1 }, 0.3)
        Utility:Tween(SplashShadow, { ImageTransparency = 1 }, 0.3)
        Utility:Tween(Scale, { Scale = 0.95 }, 0.3)

        if Blur then
            Utility:Tween(Blur, { Size = 0 }, 0.4)
        end

        task.wait(0.35)

        Splash:Destroy()
        SplashShadow:Destroy()

        if Blur then
            Blur:Destroy()
        end
    end

    PlayIntro()

    -- // Reveal collapsed bar
    Root.Size = UDim2.fromOffset(PILL_W, PILL_H)
    Root.Position = Anchor[2] + UDim2.fromOffset(0, IsBottom and 24 or -24)

    Utility:Tween(Root, { Position = Anchor[2] }, 0.55, Enum.EasingStyle.Back)
    Utility:Tween(Main, { BackgroundTransparency = 0.03 }, 0.4)
    Utility:Tween(MainStroke, { Transparency = 0 }, 0.4)
    Utility:Tween(Shadow, { ImageTransparency = 0.5 }, 0.5)
    Utility:Tween(Pill, { GroupTransparency = 0 }, 0.45)

    Refresh()

    return WindowFunctions
end

return Library
