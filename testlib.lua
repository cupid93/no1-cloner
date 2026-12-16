--[[
    Visual Command UI Library  |  v3.1  (flat "cyber" menu style)

    Same public API as v1 / v2 / v3:
        Library:CreateWindow({ Name, IntroText, IntroIcon, IntroBlur, IntroBlurIntensity, Theme, Position, Draggable, Prefix })
        Window:AddCommand(Name, {Arguments}, Description, Callback(Args, Player))
        Window:CreateNotification(Title, Text, Duration [, Kind])   -- Kind: 'info' | 'success' | 'warn' | 'error'
        Window:ChangeTheme(NameOrTable)   Window:AddTheme(Name, Table)   Window:GetThemes(NamesOnly)
        Window:ChangePrefix(Key)
        Window:Open() / :Close() / :Toggle() / :Destroy() / :RemoveCommand(Name)
        Window:CreateTab(Name)  -> Tab   adds your own sidebar tab
            Tab:AddRow(Title, Description, Callback)  Tab:AddLabel(Text)  Tab:Clear()
            Tab:SetInfo(Text)  Tab:SetEmptyText(Text)  Tab:Show()
        Window:ShowTab(Name)    opens the menu and switches to that tab

    New in v3.1:
        Window:SaveConfig(Name)  :LoadConfig(Name)  :DeleteConfig(Name)  :ListConfigs()  :SetAutoLoad(NameOrNil)
        Window:RegisterConfig(Key, Getter, Setter)   -- store your own values inside configs
        Configs sidebar tab (save / load / delete / auto-load), saved to <WindowName>/configs/*.json
        Font picker in Settings (Gotham, Inter, Montserrat, Roboto, RobotoMono, Nunito, SourceSans)
        Drop shadow, focus glow on the search bar, softer corners

    Layout:
        header  : logo + title | search bar | move handle | close
        sidebar : Commands / Themes / Configs / Settings
        content : bordered panels
    The search bar in the header filters commands. UP/DOWN to move, ENTER to run, TAB to complete, ESC to close.
    A Border colour is derived automatically; add `BorderColor` to a custom theme to override it.
]]

-- // Services
local CoreGui = game:GetService('CoreGui')
local TweenService = game:GetService('TweenService')
local UserInputService = game:GetService('UserInputService')
local TextService = game:GetService('TextService')
local Players = game:GetService('Players')
local Workspace = game:GetService('Workspace')
local Lighting = game:GetService('Lighting')
local HttpService = game:GetService('HttpService')

-- // Constants
local UI_NAME = 'Visual Command UI Library | .gg/puxxCphTnK'

local W, H = 720, 460
local HEADER_H, SIDEBAR_W, STATUS_H = 48, 190, 24
local MARGIN = 24
local ROW_H, ROW_PAD = 44, 2

-- // State
local Library = {}
local Utility = {}
local Commands = {}
local Connections = {}
local Bindings = {}

-- // Fonts
local TextClasses = { TextLabel = true, TextButton = true, TextBox = true }

local function MakeSet(Path)
    local function F(Weight)
        return Font.new(Path, Weight, Enum.FontStyle.Normal)
    end

    return {
        Regular = F(Enum.FontWeight.Regular),
        Medium = F(Enum.FontWeight.Medium),
        Bold = F(Enum.FontWeight.Bold)
    }
end

Library.FontSets = {
    Gotham = {
        Regular = Font.fromEnum(Enum.Font.Gotham),
        Medium = Font.fromEnum(Enum.Font.GothamMedium),
        Bold = Font.fromEnum(Enum.Font.GothamBold)
    },
    Inter = MakeSet('rbxasset://fonts/families/Inter.json'),
    Montserrat = MakeSet('rbxasset://fonts/families/Montserrat.json'),
    Roboto = MakeSet('rbxasset://fonts/families/Roboto.json'),
    RobotoMono = MakeSet('rbxasset://fonts/families/RobotoMono.json'),
    Nunito = MakeSet('rbxasset://fonts/families/Nunito.json'),
    SourceSans = MakeSet('rbxasset://fonts/families/SourceSansPro.json')
}

Library.FontOrder = { 'Gotham', 'Inter', 'Montserrat', 'Roboto', 'RobotoMono', 'Nunito', 'SourceSans' }
Library.FontName = 'Gotham'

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
        local Info = TweenInfo.new(Duration or 0.2, Style or Enum.EasingStyle.Quint, Direction or Enum.EasingDirection.Out)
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

        -- map the legacy Gotham weights onto the currently selected font family
        if TextClasses[ClassName] then
            local Weight = 'Regular'
            local Wanted = Properties and Properties.Font

            if Wanted == Enum.Font.GothamMedium then
                Weight = 'Medium'
            elseif Wanted == Enum.Font.GothamBold then
                Weight = 'Bold'
            end

            Object:SetAttribute('FontWeight', Weight)
            Object.FontFace = Library.FontSets[Library.FontName][Weight]
        end

        Object.Parent = Parent

        return Object
    end

    function Utility:ApplyFont(Root)
        local Set = Library.FontSets[Library.FontName]

        for _, Object in next, Root:GetDescendants() do
            if TextClasses[Object.ClassName] then
                Object.FontFace = Set[Object:GetAttribute('FontWeight') or 'Regular']
            end
        end
    end

    function Utility:Connect(Signal, Callback)
        local Connection = Signal:Connect(Callback)

        table.insert(Connections, Connection)

        return Connection
    end

    function Utility:Lighten(Color, Amount)
        local Hue, Sat, Val = Color:ToHSV()

        return Color3.fromHSV(Hue, Sat, math.clamp(Val + (Amount or 0.1), 0, 1))
    end

    function Utility:Darken(Color, Amount)
        local Hue, Sat, Val = Color:ToHSV()

        return Color3.fromHSV(Hue, Sat, math.clamp(Val - (Amount or 0.25), 0, 1))
    end

    function Utility:StringToKeyCode(String)
        if typeof(String) == 'EnumItem' then
            return String
        end

        if type(String) ~= 'string' or String == '' then
            return nil
        end

        -- full names like 'Semicolon' or 'RightShift' first, so they aren't mistaken for a letter key
        if #String > 1 then
            local Success, Result = pcall(function()
                return Enum.KeyCode[String]
            end)

            if Success and Result then
                return Result
            end
        end

        local Byte = string.byte(String:lower())

        for _, KeyCode in next, Enum.KeyCode:GetEnumItems() do
            if KeyCode.Value == Byte then
                return KeyCode
            end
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

    -- Case-insensitive lookup (Name / name / NAME all work)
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
                    local Main = Root and Root:FindFirstChild('Main')

                    if Main and Root.Visible and not Instant then
                        Utility:Tween(Main, { GroupTransparency = 1 }, 0.2)
                        task.wait(0.22)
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

-- // Themes
Library.Themes = {
    ['dark'] = {
        BackgroundColor = Color3.fromRGB(13, 13, 17),
        SecondaryColor = Color3.fromRGB(20, 20, 26),
        AccentColor = Color3.fromRGB(162, 114, 255),
        PrimaryTextColor = Color3.fromRGB(215, 215, 225),
        SecondaryTextColor = Color3.fromRGB(122, 122, 138)
    },
    ['light'] = {
        BackgroundColor = Color3.fromRGB(244, 244, 247),
        SecondaryColor = Color3.fromRGB(255, 255, 255),
        AccentColor = Color3.fromRGB(110, 70, 230),
        PrimaryTextColor = Color3.fromRGB(25, 25, 32),
        SecondaryTextColor = Color3.fromRGB(110, 110, 125)
    },
    ['midnight'] = {
        BackgroundColor = Color3.fromRGB(8, 8, 14),
        SecondaryColor = Color3.fromRGB(16, 16, 26),
        AccentColor = Color3.fromRGB(139, 92, 246),
        PrimaryTextColor = Color3.fromRGB(235, 233, 250),
        SecondaryTextColor = Color3.fromRGB(120, 116, 155)
    },
    ['ocean'] = {
        BackgroundColor = Color3.fromRGB(10, 15, 22),
        SecondaryColor = Color3.fromRGB(17, 26, 38),
        AccentColor = Color3.fromRGB(56, 189, 248),
        PrimaryTextColor = Color3.fromRGB(225, 238, 250),
        SecondaryTextColor = Color3.fromRGB(115, 140, 165)
    },
    ['emerald'] = {
        BackgroundColor = Color3.fromRGB(9, 15, 13),
        SecondaryColor = Color3.fromRGB(16, 26, 23),
        AccentColor = Color3.fromRGB(52, 211, 153),
        PrimaryTextColor = Color3.fromRGB(225, 245, 236),
        SecondaryTextColor = Color3.fromRGB(110, 145, 130)
    },
    ['rose'] = {
        BackgroundColor = Color3.fromRGB(16, 11, 13),
        SecondaryColor = Color3.fromRGB(26, 18, 22),
        AccentColor = Color3.fromRGB(251, 85, 135),
        PrimaryTextColor = Color3.fromRGB(250, 232, 238),
        SecondaryTextColor = Color3.fromRGB(160, 120, 132)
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
        SecondaryColor = Color3.fromRGB(18, 18, 18)
    },
    ['nordicdark'] = {
        BackgroundColor = Color3.fromRGB(25, 30, 35),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(135, 135, 135),
        AccentColor = Color3.fromRGB(94, 129, 172),
        SecondaryColor = Color3.fromRGB(34, 40, 46)
    },
    ['nordiclight'] = {
        BackgroundColor = Color3.fromRGB(67, 75, 94),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(170, 175, 190),
        AccentColor = Color3.fromRGB(136, 192, 208),
        SecondaryColor = Color3.fromRGB(76, 86, 106)
    },
    ['purple'] = {
        BackgroundColor = Color3.fromRGB(26, 26, 40),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(135, 135, 160),
        AccentColor = Color3.fromRGB(150, 110, 255),
        SecondaryColor = Color3.fromRGB(36, 36, 54)
    },
    ['sentinel'] = {
        BackgroundColor = Color3.fromRGB(30, 30, 30),
        PrimaryTextColor = Color3.fromRGB(130, 190, 130),
        SecondaryTextColor = Color3.fromRGB(230, 35, 70),
        AccentColor = Color3.fromRGB(130, 190, 130),
        SecondaryColor = Color3.fromRGB(38, 38, 38)
    },
    ['synapsex'] = {
        BackgroundColor = Color3.fromRGB(40, 40, 40),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(125, 125, 125),
        AccentColor = Color3.fromRGB(110, 110, 110),
        SecondaryColor = Color3.fromRGB(52, 52, 52)
    },
    ['krnl'] = {
        BackgroundColor = Color3.fromRGB(32, 32, 32),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(125, 125, 125),
        AccentColor = Color3.fromRGB(255, 120, 60),
        SecondaryColor = Color3.fromRGB(44, 44, 44)
    },
    ['scriptware'] = {
        BackgroundColor = Color3.fromRGB(24, 24, 24),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(140, 140, 140),
        AccentColor = Color3.fromRGB(0, 125, 255),
        SecondaryColor = Color3.fromRGB(36, 36, 36)
    },
    ['kiriot'] = {
        BackgroundColor = Color3.fromRGB(28, 28, 28),
        PrimaryTextColor = Color3.fromRGB(255, 255, 255),
        SecondaryTextColor = Color3.fromRGB(135, 135, 135),
        AccentColor = Color3.fromRGB(255, 170, 60),
        SecondaryColor = Color3.fromRGB(40, 40, 40)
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

    if Theme.BorderColor then
        Resolved.BorderColor = Theme.BorderColor
    else
        local _, _, Value = Resolved.BackgroundColor:ToHSV()

        if Value > 0.5 then
            Resolved.BorderColor = Utility:Darken(Resolved.BackgroundColor, 0.1)
        else
            Resolved.BorderColor = Utility:Lighten(Resolved.SecondaryColor, 0.07)
        end
    end

    return Resolved
end

Library.ThemeName = 'dark'
Library.Theme = ResolveTheme('dark')
Library.Prefix = nil

-- // Theme binding
local function Bind(Object, Property, Key)
    table.insert(Bindings, { Object, Property, Key })

    Object[Property] = Library.Theme[Key]
end

local function ApplyTheme(Animate)
    for Index = #Bindings, 1, -1 do
        local Binding = Bindings[Index]
        local Object = Binding[1]

        if not Object or not Object.Parent then
            table.remove(Bindings, Index)
        else
            local Value = Library.Theme[Binding[3]]

            if Animate then
                Utility:Tween(Object, { [Binding[2]] = Value }, 0.25)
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
    local Position = tostring(Utility:GetProperty(Properties, 'Position') or 'center'):lower():gsub('%s', '')
    local Draggable = Utility:GetProperty(Properties, 'Draggable')
    local Prefix = Utility:StringToKeyCode(Utility:GetProperty(Properties, 'Prefix')) or Utility:StringToKeyCode(';')

    if Draggable == nil then
        Draggable = true
    end

    -- // Library Properties
    Library.Prefix = Prefix

    if type(Theme) == 'table' then
        Library.Themes['custom'] = Theme
        Library.ThemeName = 'custom'
    elseif type(Theme) == 'string' and Library.Themes[Theme:lower()] then
        Library.ThemeName = Theme:lower()
    else
        Library.ThemeName = 'dark'
    end

    Library.Theme = ResolveTheme(Theme)

    -- // Reset previous window
    Utility:Destroy(true)
    Commands = {}

    -- // Placement
    local Anchors = {
        center = { Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5) },
        top = { Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, MARGIN) },
        topleft = { Vector2.new(0, 0), UDim2.new(0, MARGIN, 0, MARGIN) },
        topright = { Vector2.new(1, 0), UDim2.new(1, -MARGIN, 0, MARGIN) },
        bottom = { Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -MARGIN) },
        bottomleft = { Vector2.new(0, 1), UDim2.new(0, MARGIN, 1, -MARGIN) },
        bottomright = { Vector2.new(1, 1), UDim2.new(1, -MARGIN, 1, -MARGIN) }
    }

    local Anchor = Anchors[Position] or Anchors.center
    local ToastsOnTop = string.find(Position, 'bottom') ~= nil

    local Create = function(...)
        return Utility:Create(...)
    end

    local function Stroke(Object, Key)
        local Border = Create('UIStroke', {
            Parent = Object,
            Thickness = 1,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        })

        Bind(Border, 'Color', Key or 'BorderColor')

        return Border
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
        Visible = false,
        AnchorPoint = Anchor[1],
        Position = Anchor[2],
        Size = UDim2.fromOffset(W, H)
    })

    local ViewportSize = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1920, 1080)

    local RootScale = Create('UIScale', {
        Parent = Root,
        Scale = math.min(1, (ViewportSize.X - 24) / W, (ViewportSize.Y - 24) / H)
    })

    local BaseScale = RootScale.Scale

    -- soft drop shadow behind the window
    Create('ImageLabel', {
        Name = 'Shadow',
        Parent = Root,
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1, 60, 1, 60),
        Image = 'rbxassetid://6014261993',
        ImageColor3 = Color3.new(0, 0, 0),
        ImageTransparency = 0.55,
        ScaleType = Enum.ScaleType.Slice,
        SliceCenter = Rect.new(49, 49, 450, 450)
    })

    local Main = Create('CanvasGroup', {
        Name = 'Main',
        Parent = Root,
        BorderSizePixel = 0,
        GroupTransparency = 1,
        Size = UDim2.fromScale(1, 1)
    }, {
        Create('UICorner', { CornerRadius = UDim.new(0, 6), Name = 'MainCorner' })
    })

    Bind(Main, 'BackgroundColor3', 'BackgroundColor')
    Stroke(Main)

    -- // Header
    local Header = Create('Frame', {
        Name = 'Header',
        Parent = Main,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, HEADER_H)
    })

    local LogoArea = Create('TextButton', {
        Name = 'LogoArea',
        Parent = Header,
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = '',
        Size = UDim2.fromOffset(SIDEBAR_W, HEADER_H)
    })

    Create('ImageLabel', {
        Name = 'Logo',
        Parent = LogoArea,
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(14, 10),
        Size = UDim2.fromOffset(28, 28),
        Image = IntroIcon,
        ScaleType = Enum.ScaleType.Fit
    }, {
        Create('UICorner', { CornerRadius = UDim.new(0, 6) })
    })

    local Title = Create('TextLabel', {
        Name = 'Title',
        Parent = LogoArea,
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(52, 0),
        Size = UDim2.new(1, -60, 1, 0),
        Font = Enum.Font.GothamBold,
        Text = Name,
        TextSize = 15,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextXAlignment = Enum.TextXAlignment.Left
    })

    Bind(Title, 'TextColor3', 'PrimaryTextColor')

    local SearchHolder = Create('Frame', {
        Name = 'Search',
        Parent = Header,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(SIDEBAR_W + 8, 8),
        Size = UDim2.new(1, -(SIDEBAR_W + 8 + 84), 0, 32)
    }, {
        Create('UICorner', { CornerRadius = UDim.new(0, 6) })
    })

    Bind(SearchHolder, 'BackgroundColor3', 'SecondaryColor')

    local SearchStroke = Stroke(SearchHolder)

    -- search icon (drawn from frames, no asset ids needed)
    local SearchIcon = Create('Frame', {
        Name = 'SearchIcon',
        Parent = SearchHolder,
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(12, 8),
        Size = UDim2.fromOffset(16, 16)
    })

    local Lens = Create('Frame', {
        Name = 'Lens',
        Parent = SearchIcon,
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(1, 1),
        Size = UDim2.fromOffset(10, 10)
    }, {
        Create('UICorner', { CornerRadius = UDim.new(1, 0) })
    })

    local LensStroke = Create('UIStroke', { Parent = Lens, Thickness = 1.5 })

    Bind(LensStroke, 'Color', 'SecondaryTextColor')

    local Handle = Create('Frame', {
        Name = 'Handle',
        Parent = SearchIcon,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.fromOffset(6, 2),
        Rotation = 45
    })

    Bind(Handle, 'BackgroundColor3', 'SecondaryTextColor')

    local CommandInput = Create('TextBox', {
        Name = 'CommandInput',
        Parent = SearchHolder,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ClearTextOnFocus = false,
        Position = UDim2.fromOffset(38, 0),
        Size = UDim2.new(1, -48, 1, 0),
        Font = Enum.Font.Gotham,
        PlaceholderText = 'Search commands',
        Text = '',
        TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Left
    })

    Bind(CommandInput, 'TextColor3', 'PrimaryTextColor')
    Bind(CommandInput, 'PlaceholderColor3', 'SecondaryTextColor')

    local MoveButton = Create('TextButton', {
        Name = 'MoveButton',
        Parent = Header,
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = '',
        Position = UDim2.new(1, -72, 0, 8),
        Size = UDim2.fromOffset(30, 32)
    })

    local MoveH = Create('Frame', {
        Name = 'H',
        Parent = MoveButton,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(14, 1)
    })

    local MoveV = Create('Frame', {
        Name = 'V',
        Parent = MoveButton,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(1, 14)
    })

    Bind(MoveH, 'BackgroundColor3', 'SecondaryTextColor')
    Bind(MoveV, 'BackgroundColor3', 'SecondaryTextColor')

    local CloseButton = Create('TextButton', {
        Name = 'CloseButton',
        Parent = Header,
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Position = UDim2.new(1, -40, 0, 8),
        Size = UDim2.fromOffset(30, 32),
        Font = Enum.Font.Gotham,
        Text = '×',
        TextSize = 26
    })

    Bind(CloseButton, 'TextColor3', 'SecondaryTextColor')

    local HeaderLine = Create('Frame', {
        Name = 'HeaderLine',
        Parent = Main,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(0, HEADER_H),
        Size = UDim2.new(1, 0, 0, 1)
    })

    Bind(HeaderLine, 'BackgroundColor3', 'BorderColor')

    -- // Sidebar
    local Sidebar = Create('Frame', {
        Name = 'Sidebar',
        Parent = Main,
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(0, HEADER_H + 1),
        Size = UDim2.new(0, SIDEBAR_W, 1, -(HEADER_H + 1 + STATUS_H + 1))
    }, {
        Create('UIListLayout', { SortOrder = Enum.SortOrder.LayoutOrder }),
        Create('UIPadding', { PaddingTop = UDim.new(0, 6) })
    })

    local SidebarLine = Create('Frame', {
        Name = 'SidebarLine',
        Parent = Main,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(SIDEBAR_W, HEADER_H + 1),
        Size = UDim2.new(0, 1, 1, -(HEADER_H + 1 + STATUS_H + 1))
    })

    Bind(SidebarLine, 'BackgroundColor3', 'BorderColor')

    -- // Status bar
    local StatusLine = Create('Frame', {
        Name = 'StatusLine',
        Parent = Main,
        BorderSizePixel = 0,
        Position = UDim2.new(0, 0, 1, -(STATUS_H + 1)),
        Size = UDim2.new(1, 0, 0, 1)
    })

    Bind(StatusLine, 'BackgroundColor3', 'BorderColor')

    local StatusHints = Create('TextLabel', {
        Name = 'Hints',
        Parent = Main,
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 14, 1, -STATUS_H),
        Size = UDim2.new(0.7, 0, 0, STATUS_H),
        Font = Enum.Font.Gotham,
        Text = 'UP/DOWN  navigate     ENTER  run     TAB  complete     ESC  close',
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left
    })

    Bind(StatusHints, 'TextColor3', 'SecondaryTextColor')

    local StatusKey = Create('TextLabel', {
        Name = 'MenuKey',
        Parent = Main,
        BackgroundTransparency = 1,
        Position = UDim2.new(0.7, 0, 1, -STATUS_H),
        Size = UDim2.new(0.3, -14, 0, STATUS_H),
        Font = Enum.Font.Gotham,
        Text = '',
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Right
    })

    Bind(StatusKey, 'TextColor3', 'SecondaryTextColor')

    -- // Content + pages
    local Content = Create('Frame', {
        Name = 'Content',
        Parent = Main,
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(SIDEBAR_W + 1, HEADER_H + 1),
        Size = UDim2.new(1, -(SIDEBAR_W + 1), 1, -(HEADER_H + 1 + STATUS_H + 1))
    })

    local function CreatePage(PageName)
        return Create('Frame', {
            Name = PageName .. 'Page',
            Parent = Content,
            BackgroundTransparency = 1,
            Visible = false,
            Size = UDim2.fromScale(1, 1)
        }, {
            Create('UIPadding', {
                PaddingTop = UDim.new(0, 10),
                PaddingBottom = UDim.new(0, 10),
                PaddingLeft = UDim.new(0, 10),
                PaddingRight = UDim.new(0, 10)
            })
        })
    end

    local function CreatePanel(Parent, PanelTitle, PanelSize, PanelPosition)
        local Panel = Create('Frame', {
            Name = PanelTitle .. 'Panel',
            Parent = Parent,
            BorderSizePixel = 0,
            Position = PanelPosition or UDim2.new(),
            Size = PanelSize or UDim2.fromScale(1, 1)
        }, {
            Create('UICorner', { CornerRadius = UDim.new(0, 6) })
        })

        Bind(Panel, 'BackgroundColor3', 'SecondaryColor')
        Stroke(Panel)

        local Diamond = Create('Frame', {
            Name = 'Diamond',
            Parent = Panel,
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(14, 14),
            Size = UDim2.fromOffset(6, 6),
            Rotation = 45
        })

        Bind(Diamond, 'BackgroundColor3', 'AccentColor')

        local PanelLabel = Create('TextLabel', {
            Name = 'PanelTitle',
            Parent = Panel,
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(30, 0),
            Size = UDim2.new(1, -140, 0, 34),
            Font = Enum.Font.GothamMedium,
            Text = PanelTitle,
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left
        })

        Bind(PanelLabel, 'TextColor3', 'PrimaryTextColor')

        local RightLabel = Create('TextLabel', {
            Name = 'PanelInfo',
            Parent = Panel,
            BackgroundTransparency = 1,
            Position = UDim2.new(1, -110, 0, 0),
            Size = UDim2.new(0, 98, 0, 34),
            Font = Enum.Font.Gotham,
            Text = '',
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Right
        })

        Bind(RightLabel, 'TextColor3', 'SecondaryTextColor')

        local PanelLine = Create('Frame', {
            Name = 'PanelLine',
            Parent = Panel,
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(0, 34),
            Size = UDim2.new(1, 0, 0, 1)
        })

        Bind(PanelLine, 'BackgroundColor3', 'BorderColor')

        local Body = Create('Frame', {
            Name = 'Body',
            Parent = Panel,
            BackgroundTransparency = 1,
            ClipsDescendants = true,
            Position = UDim2.fromOffset(0, 35),
            Size = UDim2.new(1, 0, 1, -35)
        })

        return Panel, Body, RightLabel
    end

    local function CreateScroller(Parent)
        local Scroller = Create('ScrollingFrame', {
            Parent = Parent,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Size = UDim2.fromScale(1, 1),
            CanvasSize = UDim2.new(),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollBarThickness = 2,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ElasticBehavior = Enum.ElasticBehavior.Never
        }, {
            Create('UIListLayout', { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, ROW_PAD) }),
            Create('UIPadding', {
                PaddingTop = UDim.new(0, 6),
                PaddingBottom = UDim.new(0, 6),
                PaddingLeft = UDim.new(0, 6),
                PaddingRight = UDim.new(0, 8)
            })
        })

        Bind(Scroller, 'ScrollBarImageColor3', 'AccentColor')

        return Scroller
    end

    local CommandsPage = CreatePage('Commands')
    local ThemesPage = CreatePage('Themes')
    local SettingsPage = CreatePage('Settings')
    local ConfigsPage = CreatePage('Configs')

    local _, CommandsBody, CommandsInfo = CreatePanel(CommandsPage, 'Commands')
    local List = CreateScroller(CommandsBody)

    local EmptyLabel = Create('TextLabel', {
        Name = 'Empty',
        Parent = List,
        BackgroundTransparency = 1,
        Visible = false,
        Size = UDim2.new(1, 0, 0, 60),
        Font = Enum.Font.Gotham,
        Text = 'No commands found',
        TextSize = 13
    })

    Bind(EmptyLabel, 'TextColor3', 'SecondaryTextColor')

    local _, ThemesBody, ThemesInfo = CreatePanel(ThemesPage, 'Themes')
    local ThemeList = CreateScroller(ThemesBody)

    local _, ConfigsBody, ConfigsInfo = CreatePanel(ConfigsPage, 'Configs')
    local ConfigList = CreateScroller(ConfigsBody)

    ConfigList.Position = UDim2.fromOffset(0, 46)
    ConfigList.Size = UDim2.new(1, 0, 1, -46)

    local _, InterfaceBody = CreatePanel(SettingsPage, 'Interface', UDim2.new(0.5, -5, 1, 0), UDim2.new())
    local _, SessionBody = CreatePanel(SettingsPage, 'Session', UDim2.new(0.5, -5, 1, 0), UDim2.new(0.5, 5, 0, 0))

    for _, Body in next, { InterfaceBody, SessionBody } do
        Create('UIListLayout', { Parent = Body, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) })
        Create('UIPadding', {
            Parent = Body,
            PaddingTop = UDim.new(0, 10),
            PaddingLeft = UDim.new(0, 12),
            PaddingRight = UDim.new(0, 12)
        })
    end

    -- // Notification holder
    local Toasts = Create('Frame', {
        Name = 'Notifications',
        Parent = Container,
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -MARGIN, 0, MARGIN),
        Size = UDim2.new(0, 300, 1, -MARGIN * 2)
    }, {
        Create('UIListLayout', {
            SortOrder = Enum.SortOrder.LayoutOrder,
            HorizontalAlignment = Enum.HorizontalAlignment.Right,
            VerticalAlignment = ToastsOnTop and Enum.VerticalAlignment.Top or Enum.VerticalAlignment.Bottom,
            Padding = UDim.new(0, 6)
        })
    })

    -- // Runtime state
    local IsOpen = false
    local Selected = 1
    local Rows = {}
    local VisibleList = {}
    local ToastCount = 0
    local LastKeyTime = 0
    local Rebinding = false
    local CurrentTab = 'Commands'
    local Tabs = {}
    local Options = { SearchDescriptions = true, CloseOnRun = false }
    local PrefixButtonLabel

    -- // Notifications
    local function Notify(NotifTitle, Text, Duration, Kind)
        NotifTitle = tostring(NotifTitle or 'Notification')
        Text = tostring(Text or '')
        Duration = tonumber(Duration) or 5

        task.spawn(function()
            local Color = Library.Status[tostring(Kind or ''):lower()] or Library.Theme.AccentColor
            local TextHeight = 0

            if Text ~= '' then
                local Params = Instance.new('GetTextBoundsParams')

                Params.Text = Text
                Params.Font = Library.FontSets[Library.FontName].Regular
                Params.Size = 12
                Params.Width = 264

                local Success, Bounds = pcall(function()
                    return TextService:GetTextBoundsAsync(Params)
                end)

                TextHeight = Success and Bounds.Y or 16
            end

            local Height = Text == '' and 38 or 44 + TextHeight

            ToastCount += 1

            local Wrapper = Create('Frame', {
                Name = 'Notification' .. ToastCount,
                Parent = Toasts,
                BackgroundTransparency = 1,
                LayoutOrder = ToastCount,
                Size = UDim2.new(1, 0, 0, Height)
            })

            local Card = Create('Frame', {
                Name = 'Card',
                Parent = Wrapper,
                BackgroundColor3 = Library.Theme.SecondaryColor,
                BorderSizePixel = 0,
                ClipsDescendants = true,
                Position = UDim2.new(0, 340, 0, 0),
                Size = UDim2.fromScale(1, 1)
            }, {
                Create('UICorner', { CornerRadius = UDim.new(0, 6) }),
                Create('UIStroke', {
                    Color = Library.Theme.BorderColor,
                    Thickness = 1,
                    ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                })
            })

            Create('Frame', {
                Name = 'Strip',
                Parent = Card,
                BackgroundColor3 = Color,
                BorderSizePixel = 0,
                Size = UDim2.new(0, 3, 1, 0)
            })

            Create('TextLabel', {
                Name = 'Title',
                Parent = Card,
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(16, 8),
                Size = UDim2.new(1, -26, 0, 18),
                Font = Enum.Font.GothamMedium,
                Text = NotifTitle,
                TextColor3 = Library.Theme.PrimaryTextColor,
                TextSize = 13,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Left
            })

            if Text ~= '' then
                Create('TextLabel', {
                    Name = 'Text',
                    Parent = Card,
                    BackgroundTransparency = 1,
                    Position = UDim2.fromOffset(16, 27),
                    Size = UDim2.new(1, -26, 0, TextHeight),
                    Font = Enum.Font.Gotham,
                    Text = Text,
                    TextColor3 = Library.Theme.SecondaryTextColor,
                    TextSize = 12,
                    TextWrapped = true,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextYAlignment = Enum.TextYAlignment.Top
                })
            end

            local Progress = Create('Frame', {
                Name = 'Progress',
                Parent = Card,
                BackgroundColor3 = Color,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 3, 1, -2),
                Size = UDim2.new(1, -3, 0, 2)
            })

            local Dismissed = false

            Create('TextButton', {
                Name = 'Dismiss',
                Parent = Card,
                BackgroundTransparency = 1,
                Text = '',
                Size = UDim2.fromScale(1, 1),
                ZIndex = 10
            }).MouseButton1Click:Connect(function()
                Dismissed = true
            end)

            Utility:Tween(Card, { Position = UDim2.new() }, 0.35)
            Utility:Tween(Progress, { Size = UDim2.new(0, 0, 0, 2) }, Duration, Enum.EasingStyle.Linear)

            local Elapsed = 0

            while Elapsed < Duration and not Dismissed do
                Elapsed += task.wait(0.05)
            end

            Utility:Tween(Card, { Position = UDim2.new(0, 340, 0, 0) }, 0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.In)

            task.wait(0.25)

            Utility:Tween(Wrapper, { Size = UDim2.new(1, 0, 0, 0) }, 0.15)

            task.wait(0.15)

            Wrapper:Destroy()
        end)
    end

    -- // Tabs
    local function StyleTabs(Instant)
        for TabName, Tab in next, Tabs do
            local On = TabName == CurrentTab
            local Time = Instant and 0 or 0.15

            Utility:Tween(Tab.Button, { BackgroundTransparency = On and 0 or 1, BackgroundColor3 = Library.Theme.SecondaryColor }, Time)
            Utility:Tween(Tab.Label, { TextColor3 = On and Library.Theme.PrimaryTextColor or Library.Theme.SecondaryTextColor }, Time)
            Utility:Tween(Tab.Diamond, { BackgroundColor3 = On and Library.Theme.AccentColor or Library.Theme.SecondaryTextColor }, Time)
            Utility:Tween(Tab.Bar, { BackgroundTransparency = On and 0 or 1, BackgroundColor3 = Library.Theme.AccentColor }, Time)

            Tab.Page.Visible = On
        end
    end

    local function SelectTab(TabName)
        if not Tabs[TabName] then
            return
        end

        CurrentTab = TabName

        StyleTabs(false)
    end

    local function CreateTab(TabName, Page, Order)
        local Button = Create('TextButton', {
            Name = TabName .. 'Tab',
            Parent = Sidebar,
            AutoButtonColor = false,
            BorderSizePixel = 0,
            BackgroundTransparency = 1,
            LayoutOrder = Order,
            Text = '',
            Size = UDim2.new(1, 0, 0, 38)
        })

        local Bar = Create('Frame', {
            Name = 'Bar',
            Parent = Button,
            BorderSizePixel = 0,
            BackgroundTransparency = 1,
            Size = UDim2.new(0, 2, 1, 0)
        })

        local Diamond = Create('Frame', {
            Name = 'Diamond',
            Parent = Button,
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(18, 16),
            Size = UDim2.fromOffset(6, 6),
            Rotation = 45
        })

        local Label = Create('TextLabel', {
            Name = 'Label',
            Parent = Button,
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(40, 0),
            Size = UDim2.new(1, -50, 1, 0),
            Font = Enum.Font.GothamMedium,
            Text = TabName,
            TextSize = 14,
            TextXAlignment = Enum.TextXAlignment.Left
        })

        Tabs[TabName] = { Button = Button, Bar = Bar, Diamond = Diamond, Label = Label, Page = Page }

        Button.MouseButton1Click:Connect(function()
            SelectTab(TabName)
        end)

        Button.MouseEnter:Connect(function()
            if CurrentTab ~= TabName then
                Utility:Tween(Label, { TextColor3 = Library.Theme.PrimaryTextColor }, 0.12)
            end
        end)

        Button.MouseLeave:Connect(function()
            if CurrentTab ~= TabName then
                Utility:Tween(Label, { TextColor3 = Library.Theme.SecondaryTextColor }, 0.12)
            end
        end)
    end

    CreateTab('Commands', CommandsPage, 1)
    CreateTab('Themes', ThemesPage, 2)
    CreateTab('Configs', ConfigsPage, 3)
    CreateTab('Settings', SettingsPage, 4)

    -- // Selection
    local function UpdateSelection(Instant)
        for _, Entry in next, Rows do
            local On = VisibleList[Selected] == Entry
            local Transparency = On and 0.35 or 1
            local BarSize = UDim2.fromOffset(2, On and 22 or 0)

            if Instant then
                Entry.Row.BackgroundTransparency = Transparency
                Entry.Bar.Size = BarSize
            else
                Utility:Tween(Entry.Row, { BackgroundTransparency = Transparency }, 0.12)
                Utility:Tween(Entry.Bar, { Size = BarSize }, 0.12)
            end
        end
    end

    local function ScrollToSelected()
        local Top = 6 + (Selected - 1) * (ROW_H + ROW_PAD)
        local Bottom = Top + ROW_H + 6
        local Window = List.AbsoluteWindowSize.Y
        local Current = List.CanvasPosition.Y

        if Top - 6 < Current then
            List.CanvasPosition = Vector2.new(0, math.max(Top - 6, 0))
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
        local Total = 0

        for _, Entry in next, Rows do
            Total += 1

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
            elseif Options.SearchDescriptions and Entry.Command.Description:lower():find(Query, 1, true) then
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
        CommandsInfo.Text = (Query == '' and Total or #Matches) .. ' / ' .. Total

        UpdateSelection(true)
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

        local Entry = Tokens[1] and Commands[Tokens[1]:lower()]

        if not Entry then
            local Pick = VisibleList[Selected]

            if Pick then
                Entry = Pick.Command
            end
        end

        if not Entry then
            if #Tokens > 0 then
                Notify('Command not found', Tokens[1], 3, 'warn')
            end

            return false
        end

        if Commands[(Tokens[1] or ''):lower()] then
            table.remove(Tokens, 1)
        elseif #Tokens > 0 then
            table.remove(Tokens, 1)
        end

        return Execute(Entry, Tokens)
    end

    local function Autocomplete()
        local Pick = VisibleList[Selected]

        if Pick then
            CommandInput.Text = Pick.Command.Name .. (#Pick.Command.Arguments > 0 and ' ' or '')
            CommandInput.CursorPosition = #CommandInput.Text + 1
        end
    end

    -- // Open / Close
    local function Open()
        if IsOpen then
            return
        end

        IsOpen = true

        Root.Visible = true
        RootScale.Scale = BaseScale * 0.97

        Utility:Tween(RootScale, { Scale = BaseScale }, 0.25)
        Utility:Tween(Main, { GroupTransparency = 0 }, 0.2)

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

        Utility:Tween(RootScale, { Scale = BaseScale * 0.97 }, 0.2)
        Utility:Tween(Main, { GroupTransparency = 1 }, 0.18)

        task.delay(0.2, function()
            if not IsOpen then
                Root.Visible = false
            end
        end)
    end

    -- // Settings controls
    local function CreateCheckbox(Parent, Text, Default, Order, Callback)
        local State = Default

        local Row = Create('TextButton', {
            Name = Text .. 'Checkbox',
            Parent = Parent,
            BackgroundTransparency = 1,
            AutoButtonColor = false,
            Text = '',
            LayoutOrder = Order,
            Size = UDim2.new(1, 0, 0, 24)
        })

        local Box = Create('Frame', {
            Name = 'Box',
            Parent = Row,
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(16, 16)
        }, {
            Create('UICorner', { CornerRadius = UDim.new(0, 4) })
        })

        Bind(Box, 'BackgroundColor3', 'BackgroundColor')
        Stroke(Box)

        local Fill = Create('Frame', {
            Name = 'Fill',
            Parent = Box,
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = State and UDim2.fromOffset(8, 8) or UDim2.fromOffset(0, 0)
        }, {
            Create('UICorner', { CornerRadius = UDim.new(0, 2) })
        })

        Bind(Fill, 'BackgroundColor3', 'AccentColor')

        local Label = Create('TextLabel', {
            Name = 'Label',
            Parent = Row,
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(26, 0),
            Size = UDim2.new(1, -26, 1, 0),
            Font = Enum.Font.Gotham,
            Text = Text,
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left
        })

        Bind(Label, 'TextColor3', 'PrimaryTextColor')

        Row.MouseButton1Click:Connect(function()
            State = not State

            Utility:Tween(Fill, { Size = State and UDim2.fromOffset(8, 8) or UDim2.fromOffset(0, 0) }, 0.12)

            Callback(State)
        end)

        -- setter so configs can restore the tick
        return function(Value)
            State = Value and true or false

            Utility:Tween(Fill, { Size = State and UDim2.fromOffset(8, 8) or UDim2.fromOffset(0, 0) }, 0.12)
        end
    end

    local function CreateButton(Parent, Text, Order, Size, Callback)
        local Button = Create('TextButton', {
            Name = Text .. 'Button',
            Parent = Parent,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            LayoutOrder = Order,
            Size = Size,
            Font = Enum.Font.GothamMedium,
            Text = Text,
            TextSize = 13
        }, {
            Create('UICorner', { CornerRadius = UDim.new(0, 6) })
        })

        Bind(Button, 'BackgroundColor3', 'BackgroundColor')
        Bind(Button, 'TextColor3', 'PrimaryTextColor')

        local ButtonStroke = Stroke(Button)

        Button.MouseEnter:Connect(function()
            Utility:Tween(ButtonStroke, { Color = Library.Theme.AccentColor }, 0.12)
        end)

        Button.MouseLeave:Connect(function()
            Utility:Tween(ButtonStroke, { Color = Library.Theme.BorderColor }, 0.12)
        end)

        Button.MouseButton1Click:Connect(Callback)

        return Button
    end

    local function UpdatePrefixLabels()
        local KeyText = Utility:KeyCodeToString(Library.Prefix)

        StatusKey.Text = 'menu key: ' .. KeyText

        if PrefixButtonLabel then
            PrefixButtonLabel.Text = KeyText
        end
    end

    local SetSearchDesc = CreateCheckbox(InterfaceBody, 'Search command descriptions', true, 1, function(State)
        Options.SearchDescriptions = State

        Refresh()
    end)

    local SetCloseOnRun = CreateCheckbox(InterfaceBody, 'Close menu after command ran', false, 2, function(State)
        Options.CloseOnRun = State
    end)

    local KeyRow = Create('Frame', {
        Name = 'MenuKeyRow',
        Parent = InterfaceBody,
        BackgroundTransparency = 1,
        LayoutOrder = 3,
        Size = UDim2.new(1, 0, 0, 28)
    })

    local KeyRowLabel = Create('TextLabel', {
        Name = 'Label',
        Parent = KeyRow,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -100, 1, 0),
        Font = Enum.Font.Gotham,
        Text = 'Menu key',
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left
    })

    Bind(KeyRowLabel, 'TextColor3', 'PrimaryTextColor')

    PrefixButtonLabel = CreateButton(KeyRow, Utility:KeyCodeToString(Library.Prefix), 1, UDim2.fromOffset(90, 26), function()
        Rebinding = true
        PrefixButtonLabel.Text = 'press a key...'
    end)

    PrefixButtonLabel.AnchorPoint = Vector2.new(1, 0.5)
    PrefixButtonLabel.Position = UDim2.new(1, 0, 0.5, 0)

    -- font picker (click to cycle)
    local FontButton

    local function SetFont(FontKey)
        if not Library.FontSets[FontKey] then
            return
        end

        Library.FontName = FontKey

        Utility:ApplyFont(Container)

        if FontButton then
            FontButton.Text = FontKey
        end
    end

    local FontRow = Create('Frame', {
        Name = 'FontRow',
        Parent = InterfaceBody,
        BackgroundTransparency = 1,
        LayoutOrder = 4,
        Size = UDim2.new(1, 0, 0, 28)
    })

    local FontRowLabel = Create('TextLabel', {
        Name = 'Label',
        Parent = FontRow,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -120, 1, 0),
        Font = Enum.Font.Gotham,
        Text = 'Font',
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left
    })

    Bind(FontRowLabel, 'TextColor3', 'PrimaryTextColor')

    FontButton = CreateButton(FontRow, Library.FontName, 1, UDim2.fromOffset(110, 26), function()
        local Index = table.find(Library.FontOrder, Library.FontName) or 1

        SetFont(Library.FontOrder[Index % #Library.FontOrder + 1])
    end)

    FontButton.AnchorPoint = Vector2.new(1, 0.5)
    FontButton.Position = UDim2.new(1, 0, 0.5, 0)

    CreateButton(SessionBody, 'Send test notification', 1, UDim2.new(1, 0, 0, 30), function()
        Notify('Notification', 'This is how notifications look.', 4, 'success')
    end)

    CreateButton(SessionBody, 'Unload UI', 2, UDim2.new(1, 0, 0, 30), function()
        Utility:Destroy(false)
    end)

    UpdatePrefixLabels()

    -- // Themes page
    local function BuildThemes()
        for _, Child in next, ThemeList:GetChildren() do
            if Child:IsA('TextButton') then
                Child:Destroy()
            end
        end

        local Names = {}

        for ThemeName in next, Library.Themes do
            table.insert(Names, ThemeName)
        end

        table.sort(Names)

        ThemesInfo.Text = #Names .. ' themes'

        for Index, ThemeName in next, Names do
            local Resolved = ResolveTheme(ThemeName)
            local Active = ThemeName == Library.ThemeName

            local Row = Create('TextButton', {
                Name = ThemeName .. 'Theme',
                Parent = ThemeList,
                AutoButtonColor = false,
                BorderSizePixel = 0,
                BackgroundTransparency = 1,
                LayoutOrder = Index,
                Text = '',
                Size = UDim2.new(1, 0, 0, 34)
            }, {
                Create('UICorner', { CornerRadius = UDim.new(0, 4) })
            })

            Bind(Row, 'BackgroundColor3', 'BorderColor')

            for SwatchIndex, SwatchColor in next, { Resolved.BackgroundColor, Resolved.SecondaryColor, Resolved.AccentColor } do
                Create('Frame', {
                    Name = 'Swatch' .. SwatchIndex,
                    Parent = Row,
                    BackgroundColor3 = SwatchColor,
                    BorderSizePixel = 0,
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 10 + (SwatchIndex - 1) * 16, 0.5, 0),
                    Size = UDim2.fromOffset(12, 12)
                }, {
                    Create('UICorner', { CornerRadius = UDim.new(0, 2) }),
                    Create('UIStroke', { Color = Resolved.BorderColor, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
                })
            end

            local ThemeLabel = Create('TextLabel', {
                Name = 'Label',
                Parent = Row,
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(66, 0),
                Size = UDim2.new(1, -110, 1, 0),
                Font = Enum.Font.GothamMedium,
                Text = ThemeName:sub(1, 1):upper() .. ThemeName:sub(2),
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left
            })

            Bind(ThemeLabel, 'TextColor3', 'PrimaryTextColor')

            if Active then
                local Marker = Create('Frame', {
                    Name = 'Active',
                    Parent = Row,
                    BorderSizePixel = 0,
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -14, 0.5, 0),
                    Size = UDim2.fromOffset(6, 6),
                    Rotation = 45
                })

                Bind(Marker, 'BackgroundColor3', 'AccentColor')
            end

            Row.MouseEnter:Connect(function()
                Utility:Tween(Row, { BackgroundTransparency = 0.5 }, 0.12)
            end)

            Row.MouseLeave:Connect(function()
                Utility:Tween(Row, { BackgroundTransparency = 1 }, 0.12)
            end)

            Row.MouseButton1Click:Connect(function()
                Library.ThemeName = ThemeName
                Library.Theme = ResolveTheme(ThemeName)

                ApplyTheme(true)
                StyleTabs(false)
                BuildThemes()
            end)
        end
    end

    BuildThemes()

    -- // Dragging
    local function MakeDraggable(Handle)
        local Dragging = false
        local DragStart, StartPosition

        Utility:Connect(Handle.InputBegan, function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 or Input.UserInputType == Enum.UserInputType.Touch then
                Dragging = true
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
                local Delta = (Input.Position - DragStart) / BaseScale

                Root.Position = UDim2.new(
                    StartPosition.X.Scale, StartPosition.X.Offset + Delta.X * BaseScale,
                    StartPosition.Y.Scale, StartPosition.Y.Offset + Delta.Y * BaseScale
                )
            end
        end)
    end

    if Draggable then
        MakeDraggable(LogoArea)
        MakeDraggable(MoveButton)
    end

    -- // Events
    Utility:Connect(MoveButton.MouseEnter, function()
        Utility:Tween(MoveH, { BackgroundColor3 = Library.Theme.AccentColor }, 0.12)
        Utility:Tween(MoveV, { BackgroundColor3 = Library.Theme.AccentColor }, 0.12)
    end)

    Utility:Connect(MoveButton.MouseLeave, function()
        Utility:Tween(MoveH, { BackgroundColor3 = Library.Theme.SecondaryTextColor }, 0.12)
        Utility:Tween(MoveV, { BackgroundColor3 = Library.Theme.SecondaryTextColor }, 0.12)
    end)

    Utility:Connect(CloseButton.MouseEnter, function()
        Utility:Tween(CloseButton, { TextColor3 = Library.Status.error }, 0.12)
    end)

    Utility:Connect(CloseButton.MouseLeave, function()
        Utility:Tween(CloseButton, { TextColor3 = Library.Theme.SecondaryTextColor }, 0.12)
    end)

    Utility:Connect(CloseButton.MouseButton1Click, function()
        Close()
    end)

    -- accent glow on the search bar while typing
    Utility:Connect(CommandInput.Focused, function()
        Utility:Tween(SearchStroke, { Color = Library.Theme.AccentColor }, 0.15)
    end)

    Utility:Connect(CommandInput.FocusLost, function()
        Utility:Tween(SearchStroke, { Color = Library.Theme.BorderColor }, 0.15)
    end)

    Utility:Connect(CommandInput:GetPropertyChangedSignal('Text'), function()
        local PrefixText = Utility:KeyCodeToString(Library.Prefix)
        local Text = CommandInput.Text

        -- strip the prefix character that is typed when the menu opens
        if IsOpen and #PrefixText == 1 and Text:sub(1, 1) == PrefixText then
            CommandInput.Text = Text:sub(2)

            return
        end

        if CurrentTab ~= 'Commands' and Text ~= '' then
            SelectTab('Commands')
        end

        Refresh()
    end)

    Utility:Connect(CommandInput.FocusLost, function(EnterPressed)
        if not IsOpen or not EnterPressed then
            return
        end

        Submit()

        CommandInput.Text = ''

        if Options.CloseOnRun then
            Close()
        else
            task.defer(function()
                if IsOpen then
                    CommandInput:CaptureFocus()
                end
            end)
        end
    end)

    Utility:Connect(UserInputService.InputBegan, function(Input, Processed)
        if Rebinding and Input.UserInputType == Enum.UserInputType.Keyboard then
            Rebinding = false

            if Input.KeyCode ~= Enum.KeyCode.Escape then
                Library.Prefix = Input.KeyCode
            end

            UpdatePrefixLabels()

            return
        end

        if IsOpen then
            local Count = #VisibleList

            if CurrentTab == 'Commands' and Count > 0 and Input.KeyCode == Enum.KeyCode.Down then
                Select(Selected % Count + 1, true)
            elseif CurrentTab == 'Commands' and Count > 0 and Input.KeyCode == Enum.KeyCode.Up then
                Select((Selected - 2) % Count + 1, true)
            elseif Input.KeyCode == Enum.KeyCode.Tab and CurrentTab == 'Commands' then
                Autocomplete()
            elseif Input.KeyCode == Enum.KeyCode.Escape then
                Close()
            elseif not CommandInput:IsFocused() and not UserInputService:GetFocusedTextBox() and Input.KeyCode == Library.Prefix then
                Close()
            elseif not CommandInput:IsFocused() and Input.KeyCode == Enum.KeyCode.Return and CurrentTab == 'Commands' then
                Submit()

                if Options.CloseOnRun then
                    Close()
                end
            end

            return
        end

        if not Processed and Library.Prefix and Input.KeyCode == Library.Prefix then
            Open()
        end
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

            UpdatePrefixLabels()
        end
    end

    function WindowFunctions:AddTheme(ThemeName, NewTheme)
        if Library.Themes[ThemeName:lower()] then
            Utility:Log('Error', 'A Theme Already Exists With The Name ' .. ThemeName)
        else
            Library.Themes[ThemeName:lower()] = NewTheme

            BuildThemes()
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
            Library.ThemeName = 'custom'
            Library.Theme = ResolveTheme(NewTheme)
        elseif type(NewTheme) == 'string' then
            if Library.Themes[NewTheme:lower()] then
                Library.ThemeName = NewTheme:lower()
                Library.Theme = ResolveTheme(NewTheme)
            else
                Utility:Log('Error', 'Theme Doesn\'t exist: ' .. NewTheme)
            end
        else
            return
        end

        ApplyTheme(true)
        StyleTabs(false)
        BuildThemes()
    end

    function WindowFunctions:CreateNotification(NotifTitle, Text, Duration, Kind)
        Notify(NotifTitle, Text, Duration, Kind)
    end

    function WindowFunctions:ShowTab(TabName)
        TabName = tostring(TabName)

        if not Tabs[TabName] then
            return
        end

        Open()
        SelectTab(TabName)
    end

    -- Creates a sidebar tab with its own list panel. Returns an object with
    -- :AddRow(Title, Description, Callback) :AddLabel(Text) :Clear() :SetInfo(Text) :SetEmptyText(Text) :Show()
    function WindowFunctions:CreateTab(TabName)
        TabName = tostring(TabName)

        if Tabs[TabName] and Tabs[TabName].Api then
            return Tabs[TabName].Api
        end

        local Count = 0

        for _ in next, Tabs do
            Count += 1
        end

        local Page = CreatePage(TabName)
        local _, Body, Info = CreatePanel(Page, TabName)
        local Scroller = CreateScroller(Body)

        local Empty = Create('TextLabel', {
            Name = 'Empty',
            Parent = Scroller,
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 60),
            Font = Enum.Font.Gotham,
            Text = 'Nothing here yet',
            TextSize = 13
        })

        Bind(Empty, 'TextColor3', 'SecondaryTextColor')

        local Api = { Name = TabName }
        local Items = {}
        local Order = 0

        function Api:Clear()
            for _, Item in next, Items do
                Item:Destroy()
            end

            table.clear(Items)

            Order = 0
            Info.Text = ''
            Empty.Visible = true
        end

        function Api:SetInfo(Text)
            Info.Text = tostring(Text or '')
        end

        function Api:SetEmptyText(Text)
            Empty.Text = tostring(Text or '')
        end

        function Api:AddRow(RowTitle, RowDescription, RowCallback)
            Order += 1
            Empty.Visible = false

            local HasDescription = RowDescription ~= nil and tostring(RowDescription) ~= ''

            local Row = Create('Frame', {
                Name = 'Row' .. Order,
                Parent = Scroller,
                BorderSizePixel = 0,
                BackgroundTransparency = 1,
                LayoutOrder = Order,
                Size = UDim2.new(1, 0, 0, HasDescription and ROW_H or 32)
            }, {
                Create('UICorner', { CornerRadius = UDim.new(0, 4) })
            })

            Bind(Row, 'BackgroundColor3', 'BorderColor')

            local RowLabel = Create('TextLabel', {
                Name = 'Title',
                Parent = Row,
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(14, HasDescription and 6 or 0),
                Size = UDim2.new(1, -24, 0, HasDescription and 18 or 32),
                Font = Enum.Font.GothamMedium,
                Text = tostring(RowTitle or ''),
                TextSize = 14,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Left
            })

            Bind(RowLabel, 'TextColor3', 'PrimaryTextColor')

            if HasDescription then
                local DescLabel = Create('TextLabel', {
                    Name = 'Description',
                    Parent = Row,
                    BackgroundTransparency = 1,
                    Position = UDim2.fromOffset(14, 25),
                    Size = UDim2.new(1, -24, 0, 14),
                    Font = Enum.Font.Gotham,
                    Text = tostring(RowDescription),
                    TextSize = 12,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    TextXAlignment = Enum.TextXAlignment.Left
                })

                Bind(DescLabel, 'TextColor3', 'SecondaryTextColor')
            end

            if RowCallback then
                local Button = Create('TextButton', {
                    Name = 'Button',
                    Parent = Row,
                    BackgroundTransparency = 1,
                    Text = '',
                    Size = UDim2.fromScale(1, 1),
                    ZIndex = 5
                })

                Button.MouseEnter:Connect(function()
                    Utility:Tween(Row, { BackgroundTransparency = 0.5 }, 0.12)
                end)

                Button.MouseLeave:Connect(function()
                    Utility:Tween(Row, { BackgroundTransparency = 1 }, 0.12)
                end)

                Button.MouseButton1Click:Connect(function()
                    task.spawn(function()
                        local Success, Result = pcall(RowCallback)

                        if not Success then
                            Notify('Error', tostring(Result), 5, 'error')
                        end
                    end)
                end)
            end

            table.insert(Items, Row)

            return Row
        end

        function Api:AddLabel(Text)
            return Api:AddRow(Text)
        end

        function Api:Show()
            WindowFunctions:ShowTab(TabName)
        end

        CreateTab(TabName, Page, Count + 1)

        Tabs[TabName].Api = Api

        StyleTabs(true)

        return Api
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

        local Row = Create('Frame', {
            Name = CommandName .. 'CommandHolder',
            Parent = List,
            BorderSizePixel = 0,
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, ROW_H)
        }, {
            Create('UICorner', { CornerRadius = UDim.new(0, 4), Name = CommandName .. 'CommandsHolderCorner' })
        })

        Bind(Row, 'BackgroundColor3', 'BorderColor')

        local Bar = Create('Frame', {
            Name = 'SelectBar',
            Parent = Row,
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(2, 0)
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
            local Tag = Create('TextLabel', {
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

            Bind(Tag, 'BackgroundColor3', 'BackgroundColor')
            Bind(Tag, 'TextColor3', 'SecondaryTextColor')
            Stroke(Tag)
        end

        local DescriptionLabel = Create('TextLabel', {
            Name = 'Description',
            Parent = Row,
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(14, 25),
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
                CommandInput.Text = CommandName .. ' '
                CommandInput:CaptureFocus()
                CommandInput.CursorPosition = #CommandInput.Text + 1
            else
                Execute(Command, {})

                if Options.CloseOnRun then
                    Close()
                end
            end
        end)

        Refresh()
    end

    -- // Configs
    local Registered = {}
    local LastLoaded
    local Safe = (tostring(Name):gsub('[^%w_%-]', '_'))
    local ConfigFolder = Safe .. '/configs'

    local CanFile = type(writefile) == 'function' and type(readfile) == 'function' and type(isfile) == 'function'
        and type(makefolder) == 'function' and type(isfolder) == 'function' and type(listfiles) == 'function'

    local function EnsureFolder()
        if not CanFile then
            return false
        end

        pcall(function()
            if not isfolder(Safe) then
                makefolder(Safe)
            end

            if not isfolder(ConfigFolder) then
                makefolder(ConfigFolder)
            end
        end)

        return true
    end

    local function CleanName(Text)
        local Clean = tostring(Text or ''):gsub('[^%w _%-]', '')

        Clean = Clean:gsub('^%s+', ''):gsub('%s+$', '')

        return Clean
    end

    local function ColorToTable(Color)
        return { math.floor(Color.R * 255 + 0.5), math.floor(Color.G * 255 + 0.5), math.floor(Color.B * 255 + 0.5) }
    end

    local function Collect()
        local Pos = Root.Position

        local Data = {
            Version = 1,
            Theme = Library.ThemeName,
            Font = Library.FontName,
            Prefix = Library.Prefix and Library.Prefix.Name,
            SearchDescriptions = Options.SearchDescriptions,
            CloseOnRun = Options.CloseOnRun,
            Position = { Pos.X.Scale, Pos.X.Offset, Pos.Y.Scale, Pos.Y.Offset },
            Custom = {}
        }

        if Library.ThemeName == 'custom' then
            Data.CustomTheme = {}

            for Key, Value in next, Library.Theme do
                Data.CustomTheme[Key] = ColorToTable(Value)
            end
        end

        for Key, Entry in next, Registered do
            local Success, Value = pcall(Entry.Get)

            if Success then
                Data.Custom[Key] = Value
            end
        end

        return Data
    end

    local function Apply(Data)
        LastLoaded = Data

        if type(Data.CustomTheme) == 'table' then
            local Custom = {}

            for Key, Value in next, Data.CustomTheme do
                Custom[Key] = Color3.fromRGB(Value[1], Value[2], Value[3])
            end

            WindowFunctions:ChangeTheme(Custom)
        elseif type(Data.Theme) == 'string' and Library.Themes[Data.Theme] then
            WindowFunctions:ChangeTheme(Data.Theme)
        end

        if Data.Font then
            SetFont(Data.Font)
        end

        if Data.Prefix then
            WindowFunctions:ChangePrefix(Data.Prefix)
        end

        if Data.SearchDescriptions ~= nil then
            Options.SearchDescriptions = Data.SearchDescriptions
            SetSearchDesc(Data.SearchDescriptions)
        end

        if Data.CloseOnRun ~= nil then
            Options.CloseOnRun = Data.CloseOnRun
            SetCloseOnRun(Data.CloseOnRun)
        end

        if type(Data.Position) == 'table' and #Data.Position == 4 then
            Root.Position = UDim2.new(Data.Position[1], Data.Position[2], Data.Position[3], Data.Position[4])
        end

        for Key, Entry in next, Registered do
            if Data.Custom and Data.Custom[Key] ~= nil then
                pcall(Entry.Set, Data.Custom[Key])
            end
        end

        Refresh()
    end

    local function ListConfigs()
        local Names = {}

        if not EnsureFolder() then
            return Names
        end

        local Success, Files = pcall(listfiles, ConfigFolder)

        if Success then
            for _, Path in next, Files do
                local ConfigName = tostring(Path):match('([^/\\]+)%.json$')

                if ConfigName then
                    table.insert(Names, ConfigName)
                end
            end
        end

        table.sort(Names, function(A, B)
            return A:lower() < B:lower()
        end)

        return Names
    end

    local function GetAutoLoad()
        if not EnsureFolder() then
            return nil
        end

        local Path = ConfigFolder .. '/autoload.txt'

        if isfile(Path) then
            local Value = CleanName(readfile(Path))

            if Value ~= '' and isfile(ConfigFolder .. '/' .. Value .. '.json') then
                return Value
            end
        end
    end

    local BuildConfigs

    local function SaveConfig(ConfigName)
        if not EnsureFolder() then
            return false, 'Your executor has no file functions'
        end

        local Clean = CleanName(ConfigName)

        if Clean == '' then
            return false, 'Enter a config name first'
        end

        local Success, Result = pcall(function()
            writefile(ConfigFolder .. '/' .. Clean .. '.json', HttpService:JSONEncode(Collect()))
        end)

        if not Success then
            return false, tostring(Result)
        end

        BuildConfigs()

        return true, Clean
    end

    local function LoadConfig(ConfigName)
        if not EnsureFolder() then
            return false, 'Your executor has no file functions'
        end

        local Clean = CleanName(ConfigName)
        local Path = ConfigFolder .. '/' .. Clean .. '.json'

        if Clean == '' or not isfile(Path) then
            return false, 'Config not found: ' .. tostring(ConfigName)
        end

        local Success, Data = pcall(function()
            return HttpService:JSONDecode(readfile(Path))
        end)

        if not Success or type(Data) ~= 'table' then
            return false, 'Config file is corrupted'
        end

        Apply(Data)

        return true, Clean
    end

    local function DeleteConfig(ConfigName)
        local Clean = CleanName(ConfigName)
        local Path = ConfigFolder .. '/' .. Clean .. '.json'

        if not CanFile or not isfile(Path) then
            return false, 'Config not found'
        end

        local Success, Result = pcall(delfile, Path)

        if not Success then
            return false, tostring(Result)
        end

        if GetAutoLoad() == nil and isfile(ConfigFolder .. '/autoload.txt') then
            pcall(delfile, ConfigFolder .. '/autoload.txt')
        end

        BuildConfigs()

        return true, Clean
    end

    local function SetAutoLoad(ConfigName)
        if not EnsureFolder() then
            return false
        end

        local Path = ConfigFolder .. '/autoload.txt'

        if ConfigName then
            writefile(Path, CleanName(ConfigName))
        elseif isfile(Path) then
            pcall(delfile, Path)
        end

        BuildConfigs()

        return true
    end

    -- Configs tab UI
    local NameBox = Create('TextBox', {
        Name = 'ConfigName',
        Parent = ConfigsBody,
        BorderSizePixel = 0,
        ClearTextOnFocus = false,
        Position = UDim2.fromOffset(10, 8),
        Size = UDim2.new(1, -96, 0, 30),
        Font = Enum.Font.Gotham,
        PlaceholderText = 'Config name',
        Text = '',
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left
    }, {
        Create('UICorner', { CornerRadius = UDim.new(0, 6) }),
        Create('UIPadding', { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) })
    })

    Bind(NameBox, 'BackgroundColor3', 'BackgroundColor')
    Bind(NameBox, 'TextColor3', 'PrimaryTextColor')
    Bind(NameBox, 'PlaceholderColor3', 'SecondaryTextColor')
    Stroke(NameBox)

    local SaveButton = CreateButton(ConfigsBody, 'Save', 1, UDim2.fromOffset(76, 30), function()
        local Success, Result = SaveConfig(NameBox.Text)

        Notify(Success and 'Config saved' or 'Save failed', tostring(Result), 3, Success and 'success' or 'error')
    end)

    SaveButton.Position = UDim2.new(1, -86, 0, 8)

    local ConfigEmpty = Create('TextLabel', {
        Name = 'Empty',
        Parent = ConfigList,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 60),
        Font = Enum.Font.Gotham,
        Text = 'No configs saved yet',
        TextSize = 13
    })

    Bind(ConfigEmpty, 'TextColor3', 'SecondaryTextColor')

    BuildConfigs = function()
        for _, Child in next, ConfigList:GetChildren() do
            if Child:IsA('Frame') then
                Child:Destroy()
            end
        end

        if not CanFile then
            ConfigEmpty.Text = 'Executor has no file functions'
            ConfigEmpty.Visible = true
            ConfigsInfo.Text = ''

            return
        end

        ConfigEmpty.Text = 'No configs saved yet'

        local Names = ListConfigs()
        local Auto = GetAutoLoad()

        ConfigEmpty.Visible = #Names == 0
        ConfigsInfo.Text = #Names .. (#Names == 1 and ' config' or ' configs')

        for Index, ConfigName in next, Names do
            local Row = Create('Frame', {
                Name = ConfigName .. 'Config',
                Parent = ConfigList,
                BorderSizePixel = 0,
                BackgroundTransparency = 0.5,
                LayoutOrder = Index,
                Size = UDim2.new(1, 0, 0, 36)
            }, {
                Create('UICorner', { CornerRadius = UDim.new(0, 4) })
            })

            Bind(Row, 'BackgroundColor3', 'BorderColor')

            local RowLabel = Create('TextLabel', {
                Name = 'Label',
                Parent = Row,
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(14, 0),
                Size = UDim2.new(1, -210, 1, 0),
                Font = Enum.Font.GothamMedium,
                Text = ConfigName,
                TextSize = 13,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Left
            })

            Bind(RowLabel, 'TextColor3', 'PrimaryTextColor')

            local function Place(Button, Offset)
                Button.AnchorPoint = Vector2.new(1, 0.5)
                Button.Position = UDim2.new(1, -Offset, 0.5, 0)
            end

            Place(CreateButton(Row, 'Delete', 1, UDim2.fromOffset(54, 24), function()
                local Success, Result = DeleteConfig(ConfigName)

                Notify(Success and 'Config deleted' or 'Delete failed', tostring(Result), 3, Success and 'success' or 'error')
            end), 8)

            Place(CreateButton(Row, Auto == ConfigName and 'Auto ✓' or 'Auto', 2, UDim2.fromOffset(62, 24), function()
                SetAutoLoad(Auto ~= ConfigName and ConfigName or nil)

                Notify('Auto-load', Auto ~= ConfigName and (ConfigName .. ' loads on start') or 'Auto-load off', 3, 'info')
            end), 68)

            Place(CreateButton(Row, 'Load', 3, UDim2.fromOffset(54, 24), function()
                local Success, Result = LoadConfig(ConfigName)

                Notify(Success and 'Config loaded' or 'Load failed', tostring(Result), 3, Success and 'success' or 'error')
            end), 136)
        end
    end

    function WindowFunctions:SaveConfig(ConfigName)
        return SaveConfig(ConfigName)
    end

    function WindowFunctions:LoadConfig(ConfigName)
        return LoadConfig(ConfigName)
    end

    function WindowFunctions:DeleteConfig(ConfigName)
        return DeleteConfig(ConfigName)
    end

    function WindowFunctions:ListConfigs()
        return ListConfigs()
    end

    function WindowFunctions:SetAutoLoad(ConfigName)
        return SetAutoLoad(ConfigName)
    end

    -- Lets your script save its own settings inside configs
    function WindowFunctions:RegisterConfig(Key, Getter, Setter)
        Registered[Key] = { Get = Getter, Set = Setter }

        if LastLoaded and LastLoaded.Custom and LastLoaded.Custom[Key] ~= nil then
            pcall(Setter, LastLoaded.Custom[Key])
        end
    end

    BuildConfigs()

    do
        local Auto = GetAutoLoad()

        if Auto then
            LoadConfig(Auto)
        end
    end

    -- // Intro (flat splash)
    local function PlayIntro()
        local Blur

        if IntroBlur == true then
            Blur = Create('BlurEffect', { Name = 'VisualIntroBlur', Size = 0, Parent = Lighting })

            Utility:Tween(Blur, { Size = IntroBlurIntensity }, 0.5)
        end

        local Splash = Create('CanvasGroup', {
            Name = 'Splash',
            Parent = Container,
            BackgroundColor3 = Library.Theme.BackgroundColor,
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(300, 150),
            GroupTransparency = 1
        }, {
            Create('UICorner', { CornerRadius = UDim.new(0, 6) }),
            Create('UIStroke', { Color = Library.Theme.BorderColor, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
        })

        Create('ImageLabel', {
            Name = 'IntroImage',
            Parent = Splash,
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(22, 22),
            Size = UDim2.fromOffset(48, 48),
            Image = IntroIcon,
            ScaleType = Enum.ScaleType.Fit
        }, {
            Create('UICorner', { CornerRadius = UDim.new(0, 6) })
        })

        Create('TextLabel', {
            Name = 'IntroText',
            Parent = Splash,
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(82, 24),
            Size = UDim2.new(1, -96, 0, 24),
            Font = Enum.Font.GothamBold,
            Text = IntroText,
            TextColor3 = Library.Theme.PrimaryTextColor,
            TextSize = 17,
            TextTruncate = Enum.TextTruncate.AtEnd,
            TextXAlignment = Enum.TextXAlignment.Left
        })

        local Status = Create('TextLabel', {
            Name = 'Status',
            Parent = Splash,
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(82, 48),
            Size = UDim2.new(1, -96, 0, 18),
            Font = Enum.Font.Gotham,
            Text = 'initializing',
            TextColor3 = Library.Theme.SecondaryTextColor,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left
        })

        local Track = Create('Frame', {
            Name = 'Track',
            Parent = Splash,
            BackgroundColor3 = Library.Theme.SecondaryColor,
            BorderSizePixel = 0,
            Position = UDim2.new(0, 22, 1, -38),
            Size = UDim2.new(1, -44, 0, 3)
        })

        local Fill = Create('Frame', {
            Name = 'Fill',
            Parent = Track,
            BackgroundColor3 = Library.Theme.AccentColor,
            BorderSizePixel = 0,
            Size = UDim2.fromScale(0, 1)
        })

        Utility:Tween(Splash, { GroupTransparency = 0 }, 0.25)
        Utility:Tween(Fill, { Size = UDim2.fromScale(1, 1) }, 1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)

        task.wait(0.45)
        Status.Text = 'loading commands'
        task.wait(0.45)
        Status.Text = 'building interface'
        task.wait(0.4)
        Status.Text = 'ready'
        task.wait(0.25)

        Utility:Tween(Splash, { GroupTransparency = 1 }, 0.25)

        if Blur then
            Utility:Tween(Blur, { Size = 0 }, 0.35)
        end

        task.wait(0.3)

        Splash:Destroy()

        if Blur then
            Blur:Destroy()
        end
    end

    PlayIntro()

    -- // Start
    SelectTab('Commands')
    StyleTabs(true)
    Refresh()

    Notify('Loaded', 'Press ' .. Utility:KeyCodeToString(Library.Prefix) .. ' to open the menu.', 5, 'success')

    return WindowFunctions
end

return Library
