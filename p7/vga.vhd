library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity vga_controller is
    Port (
        i_clk   : in  STD_LOGIC;                     -- 板子原始時脈 100MHz
        i_rst   : in  STD_LOGIC;                     -- 重置信號 (高電位有效)
        o_hsync : out STD_LOGIC;                     -- 水平同步信號
        o_vsync : out STD_LOGIC;                     -- 垂直同步信號
        o_red   : out STD_LOGIC_VECTOR(3 downto 0);  -- 紅色輸出
        o_green : out STD_LOGIC_VECTOR(3 downto 0);  -- 綠色輸出
        o_blue  : out STD_LOGIC_VECTOR(3 downto 0)   -- 藍色輸出
    );
end vga_controller;

architecture Behavioral of vga_controller is

    ------------------------------------------------------------------
    -- 水平時序參數 (800x600 @ 60Hz)
    ------------------------------------------------------------------
    constant h_display : integer := 800;
    constant h_fp      : integer := 40;
    constant h_sync    : integer := 128;
    constant h_bp      : integer := 88;
    constant h_total   : integer := 1056;

    -- 垂直時序參數
    constant v_display : integer := 600;
    constant v_fp      : integer := 1;
    constant v_sync    : integer := 4;
    constant v_bp      : integer := 23;
    constant v_total   : integer := 628;

    constant clk_freq   : integer := 100_000_000;
    constant pixel_freq : integer := 39_791_680;
    constant acc_width  : integer := 32;

    ------------------------------------------------------------------
    -- 形狀大小
    ------------------------------------------------------------------
    constant SQ_SIZE  : integer := 100;        -- 粉色正方形邊長
    constant CIR_RAD  : integer := 50;         -- 綠色圓形半徑
    constant CIR_SIZE : integer := 2*CIR_RAD;  -- 圓形外框邊長
    constant TRI_SIZE : integer := 120;        -- 紫色三角形 底寬 = 高

    ------------------------------------------------------------------
    -- 移動速度 (每一張畫面移動幾個像素)，速度不同才容易互相交疊
    ------------------------------------------------------------------
    constant SQ_VX  : integer := 3;
    constant SQ_VY  : integer := 2;
    constant CIR_VX : integer := 4;
    constant CIR_VY : integer := 3;
    constant TRI_VX : integer := 2;
    constant TRI_VY : integer := 4;

    ------------------------------------------------------------------
    -- 顏色 (每個通道 0~15)
    ------------------------------------------------------------------
    constant PURPLE_R : integer := 9;   constant PURPLE_G : integer := 0;  constant PURPLE_B : integer := 15;
    constant GREEN_R  : integer := 0;   constant GREEN_G  : integer := 15; constant GREEN_B  : integer := 0;
    constant PINK_R   : integer := 15;  constant PINK_G   : integer := 6;  constant PINK_B   : integer := 12;
    constant BG_R     : integer := 0;   constant BG_G     : integer := 0;  constant BG_B     : integer := 0;  -- 背景黑色

    ------------------------------------------------------------------
    -- 計數器 / 除頻
    ------------------------------------------------------------------
    signal acc      : unsigned(acc_width-1 downto 0) := (others => '0');
    signal pixel_en : STD_LOGIC := '0';
    signal h_count  : integer range 0 to h_total-1 := 0;
    signal v_count  : integer range 0 to v_total-1 := 0;

    ------------------------------------------------------------------
    -- 形狀位置 (左上角座標) 與方向 ('1' = 往右 / 往下)
    ------------------------------------------------------------------
    signal sq_x  : integer range 0 to 1023 := 80;
    signal sq_y  : integer range 0 to 1023 := 60;
    signal sq_dx : STD_LOGIC := '1';
    signal sq_dy : STD_LOGIC := '1';

    signal cir_x  : integer range 0 to 1023 := 500;
    signal cir_y  : integer range 0 to 1023 := 250;
    signal cir_dx : STD_LOGIC := '0';
    signal cir_dy : STD_LOGIC := '1';

    signal tri_x  : integer range 0 to 1023 := 300;
    signal tri_y  : integer range 0 to 1023 := 400;
    signal tri_dx : STD_LOGIC := '1';
    signal tri_dy : STD_LOGIC := '0';

    ------------------------------------------------------------------
    -- 管線第一級：判斷這個像素在哪些形狀裡面
    ------------------------------------------------------------------
    signal s1_active : STD_LOGIC := '0';
    signal s1_in_sq  : STD_LOGIC := '0';
    signal s1_in_cir : STD_LOGIC := '0';
    signal s1_in_tri : STD_LOGIC := '0';
    signal s1_hsync  : STD_LOGIC := '0';
    signal s1_vsync  : STD_LOGIC := '0';

    ------------------------------------------------------------------
    -- 反彈：往正方向走碰到邊界就反向，往負方向走碰到 0 就反向
    ------------------------------------------------------------------
    procedure bounce (
        variable pos   : inout integer;
        variable dir   : inout STD_LOGIC;
        constant size  : in    integer;
        constant spd   : in    integer;
        constant limit : in    integer) is
    begin
        if dir = '1' then
            if pos + size + spd >= limit then
                pos := limit - size;
                dir := '0';
            else
                pos := pos + spd;
            end if;
        else
            if pos <= spd then
                pos := 0;
                dir := '1';
            else
                pos := pos - spd;
            end if;
        end if;
    end procedure;

begin

    ------------------------------------------------------------------
    -- Process 0：除頻器 (產生 pixel_en 脈波)
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            acc      <= (others => '0');
            pixel_en <= '0';
        elsif rising_edge(i_clk) then
            if acc + pixel_freq >= clk_freq then
                acc      <= acc + pixel_freq - clk_freq;
                pixel_en <= '1';
            else
                acc      <= acc + pixel_freq;
                pixel_en <= '0';
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 1：水平計數器 h_count
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            h_count <= 0;
        elsif rising_edge(i_clk) then
            if pixel_en = '1' then
                if h_count = h_total - 1 then
                    h_count <= 0;
                else
                    h_count <= h_count + 1;
                end if;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 2：垂直計數器 v_count
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            v_count <= 0;
        elsif rising_edge(i_clk) then
            if pixel_en = '1' then
                if h_count = h_total - 1 then
                    if v_count = v_total - 1 then
                        v_count <= 0;
                    else
                        v_count <= v_count + 1;
                    end if;
                end if;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 3：移動與反彈
    -- 每張畫面最後一個像素 (在垂直遮沒區) 更新一次位置，畫面不會撕裂
    ------------------------------------------------------------------
    process(i_clk, i_rst)
        variable x, y   : integer range 0 to 1023;
        variable dx, dy : STD_LOGIC;
    begin
        if i_rst = '1' then
            sq_x  <= 80;  sq_y  <= 60;  sq_dx  <= '1'; sq_dy  <= '1';
            cir_x <= 500; cir_y <= 250; cir_dx <= '0'; cir_dy <= '1';
            tri_x <= 300; tri_y <= 400; tri_dx <= '1'; tri_dy <= '0';
        elsif rising_edge(i_clk) then
            if pixel_en = '1' and h_count = h_total - 1 and v_count = v_total - 1 then
                -- 粉色正方形
                x := sq_x; y := sq_y; dx := sq_dx; dy := sq_dy;
                bounce(x, dx, SQ_SIZE, SQ_VX, h_display);
                bounce(y, dy, SQ_SIZE, SQ_VY, v_display);
                sq_x <= x; sq_y <= y; sq_dx <= dx; sq_dy <= dy;

                -- 綠色圓形
                x := cir_x; y := cir_y; dx := cir_dx; dy := cir_dy;
                bounce(x, dx, CIR_SIZE, CIR_VX, h_display);
                bounce(y, dy, CIR_SIZE, CIR_VY, v_display);
                cir_x <= x; cir_y <= y; cir_dx <= dx; cir_dy <= dy;

                -- 紫色三角形
                x := tri_x; y := tri_y; dx := tri_dx; dy := tri_dy;
                bounce(x, dx, TRI_SIZE, TRI_VX, h_display);
                bounce(y, dy, TRI_SIZE, TRI_VY, v_display);
                tri_x <= x; tri_y <= y; tri_dx <= dx; tri_dy <= dy;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 4：管線第一級 — 形狀判斷 + 同步信號 (正極性)
    ------------------------------------------------------------------
    process(i_clk, i_rst)
        variable rx, ry : integer range -2200 to 2200;
        variable tdx    : integer range -2200 to 2200;
        variable tdy    : integer range -1100 to 1100;
    begin
        if i_rst = '1' then
            s1_active <= '0';
            s1_in_sq  <= '0';
            s1_in_cir <= '0';
            s1_in_tri <= '0';
            s1_hsync  <= '0';
            s1_vsync  <= '0';
        elsif rising_edge(i_clk) then
            if pixel_en = '1' then

                -- 同步信號
                if (h_count >= h_display + h_fp) and (h_count < h_display + h_fp + h_sync) then
                    s1_hsync <= '1';
                else
                    s1_hsync <= '0';
                end if;

                if (v_count >= v_display + v_fp) and (v_count < v_display + v_fp + v_sync) then
                    s1_vsync <= '1';
                else
                    s1_vsync <= '0';
                end if;

                -- 可視區域
                if (h_count < h_display) and (v_count < v_display) then
                    s1_active <= '1';
                else
                    s1_active <= '0';
                end if;

                -- 粉色正方形：在外框內就算
                if (h_count >= sq_x) and (h_count < sq_x + SQ_SIZE) and
                   (v_count >= sq_y) and (v_count < sq_y + SQ_SIZE) then
                    s1_in_sq <= '1';
                else
                    s1_in_sq <= '0';
                end if;

                -- 綠色圓形：(x-cx)^2 + (y-cy)^2 <= r^2
                rx := h_count - (cir_x + CIR_RAD);
                ry := v_count - (cir_y + CIR_RAD);
                if (rx >= -CIR_RAD) and (rx <= CIR_RAD) and
                   (ry >= -CIR_RAD) and (ry <= CIR_RAD) then
                    if rx*rx + ry*ry <= CIR_RAD*CIR_RAD then
                        s1_in_cir <= '1';
                    else
                        s1_in_cir <= '0';
                    end if;
                else
                    s1_in_cir <= '0';
                end if;

                -- 紫色三角形 (尖端朝上)：|2*dx - W| <= dy，免用乘法
                if (h_count >= tri_x) and (h_count < tri_x + TRI_SIZE) and
                   (v_count >= tri_y) and (v_count < tri_y + TRI_SIZE) then
                    tdx := 2*(h_count - tri_x) - TRI_SIZE;
                    tdy := v_count - tri_y;
                    if abs(tdx) <= tdy then
                        s1_in_tri <= '1';
                    else
                        s1_in_tri <= '0';
                    end if;
                else
                    s1_in_tri <= '0';
                end if;

            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 5：管線第二級 — 混色輸出
    -- 重疊的地方取所有形狀顏色的平均，產生融合色
    ------------------------------------------------------------------
    process(i_clk, i_rst)
        variable sum_r, sum_g, sum_b : integer range 0 to 45;
        variable cnt                 : integer range 0 to 3;
        variable out_r, out_g, out_b : integer range 0 to 15;
    begin
        if i_rst = '1' then
            o_hsync <= '0';
            o_vsync <= '0';
            o_red   <= "0000";
            o_green <= "0000";
            o_blue  <= "0000";
        elsif rising_edge(i_clk) then
            if pixel_en = '1' then
                -- 同步信號跟顏色一起延遲一級，保持對齊
                o_hsync <= s1_hsync;
                o_vsync <= s1_vsync;

                sum_r := 0; sum_g := 0; sum_b := 0; cnt := 0;

                if s1_in_tri = '1' then
                    sum_r := sum_r + PURPLE_R; sum_g := sum_g + PURPLE_G; sum_b := sum_b + PURPLE_B;
                    cnt := cnt + 1;
                end if;
                if s1_in_cir = '1' then
                    sum_r := sum_r + GREEN_R;  sum_g := sum_g + GREEN_G;  sum_b := sum_b + GREEN_B;
                    cnt := cnt + 1;
                end if;
                if s1_in_sq = '1' then
                    sum_r := sum_r + PINK_R;   sum_g := sum_g + PINK_G;   sum_b := sum_b + PINK_B;
                    cnt := cnt + 1;
                end if;

                if s1_active = '0' then
                    out_r := 0; out_g := 0; out_b := 0;               -- 遮沒區一定要輸出 0
                elsif cnt = 0 then
                    out_r := BG_R; out_g := BG_G; out_b := BG_B;      -- 背景
                elsif cnt = 1 then
                    out_r := sum_r; out_g := sum_g; out_b := sum_b;   -- 單一形狀
                elsif cnt = 2 then
                    out_r := sum_r / 2; out_g := sum_g / 2; out_b := sum_b / 2;   -- 兩個重疊
                else
                    -- 三個重疊：除以 3 用 *11/32 近似，省掉除法器
                    out_r := (sum_r * 11) / 32;
                    out_g := (sum_g * 11) / 32;
                    out_b := (sum_b * 11) / 32;
                end if;

                o_red   <= std_logic_vector(to_unsigned(out_r, 4));
                o_green <= std_logic_vector(to_unsigned(out_g, 4));
                o_blue  <= std_logic_vector(to_unsigned(out_b, 4));
            end if;
        end if;
    end process;

end Behavioral;
