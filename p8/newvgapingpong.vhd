library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity pong_vga is
    Port (
        i_clk         : in  STD_LOGIC;                     -- 板子原始時脈 100MHz
        i_rst         : in  STD_LOGIC;                     -- 重置信號 (高電位有效)

        -- 左邊板子控制 (建議接按鈕，高電位有效)
        i_left_up     : in  STD_LOGIC;
        i_left_down   : in  STD_LOGIC;

        -- 右邊板子控制 (建議接按鈕，高電位有效)
        i_right_up    : in  STD_LOGIC;
        i_right_down  : in  STD_LOGIC;

        o_hsync       : out STD_LOGIC;                     -- 水平同步信號
        o_vsync       : out STD_LOGIC;                     -- 垂直同步信號
        o_red         : out STD_LOGIC_VECTOR(3 downto 0);  -- 紅色輸出
        o_green       : out STD_LOGIC_VECTOR(3 downto 0);  -- 綠色輸出
        o_blue        : out STD_LOGIC_VECTOR(3 downto 0);  -- 藍色輸出

        -- 分數輸出 (0~9，可接七段解碼器或另外的顯示模組)
        o_score_left  : out STD_LOGIC_VECTOR(3 downto 0);
        o_score_right : out STD_LOGIC_VECTOR(3 downto 0)
    );
end pong_vga;

architecture Behavioral of pong_vga is

    ------------------------------------------------------------------
    -- VGA 800x600 @ 60Hz 時序參數 (與原始程式相同)
    ------------------------------------------------------------------
    constant h_display : integer := 800;
    constant h_fp      : integer := 40;
    constant h_sync    : integer := 128;
    constant h_bp      : integer := 88;
    constant h_total   : integer := 1056;

    constant v_display : integer := 600;
    constant v_fp      : integer := 1;
    constant v_sync    : integer := 4;
    constant v_bp      : integer := 23;
    constant v_total   : integer := 628;

    constant clk_freq   : integer := 100_000_000;
    constant pixel_freq : integer := 39_791_680;
    constant acc_width  : integer := 32;

    signal acc      : unsigned(acc_width-1 downto 0) := (others => '0');
    signal pixel_en : STD_LOGIC := '0';
    signal h_count  : integer range 0 to h_total-1 := 0;
    signal v_count  : integer range 0 to v_total-1 := 0;

    ------------------------------------------------------------------
    -- 畫面分區：上方計分列 (0 ~ field_top-1)，下方球場 (field_top ~ 599)
    ------------------------------------------------------------------
    constant field_top    : integer := 100;  -- 球場上緣，球和板子不會超過這裡
    constant field_height : integer := v_display - field_top;
    constant line_height  : integer := 4;    -- 分隔線粗細 (包含在計分列最下方)

    ------------------------------------------------------------------
    -- 遊戲參數：板子 (paddle)
    ------------------------------------------------------------------
    constant paddle_width  : integer := 15;
    constant paddle_height : integer := 100;
    constant paddle_speed  : integer := 5;   -- 每個畫面刷新移動的像素數
    constant paddle_margin : integer := 30;  -- 板子離左右邊界的距離

    constant left_paddle_x  : integer := paddle_margin;
    constant right_paddle_x : integer := h_display - paddle_margin - paddle_width;

    signal paddle_left_y  : integer range field_top to v_display-paddle_height
                             := field_top + (field_height-paddle_height)/2;
    signal paddle_right_y : integer range field_top to v_display-paddle_height
                             := field_top + (field_height-paddle_height)/2;

    ------------------------------------------------------------------
    -- 遊戲參數：球 (ball)
    ------------------------------------------------------------------
    constant ball_size  : integer := 15;
    constant ball_speed : integer := 4;

    signal ball_x  : integer range 0 to h_display := h_display/2 - ball_size/2;
    signal ball_y  : integer range 0 to v_display := field_top + field_height/2 - ball_size/2;
    signal ball_dx : integer := ball_speed;   -- 水平速度 (可正可負)
    signal ball_dy : integer := ball_speed;   -- 垂直速度 (可正可負)

    signal next_ball_x     : integer;  -- 若本次移動，球下一步的 x 座標
    signal next_ball_y     : integer;  -- 若本次移動，球下一步的 y 座標
    signal hit_left_paddle  : STD_LOGIC;  -- 這一步是否會撞到左邊板子
    signal hit_right_paddle : STD_LOGIC;  -- 這一步是否會撞到右邊板子

    ------------------------------------------------------------------
    -- 分數
    ------------------------------------------------------------------
    signal score_left  : integer range 0 to 9 := 0;
    signal score_right : integer range 0 to 9 := 0;

    signal game_over   : STD_LOGIC := '0';
    
    type ball_state_t is (S_PLAY, S_SCORE_LEFT, S_SCORE_RIGHT,
                          S_SERVE_LEFT, S_SERVE_RIGHT, S_GAME_OVER);
    signal ball_state : ball_state_t := S_PLAY;

    ------------------------------------------------------------------
    -- 發球：得分的一方發球，球先黏在發球方板子上，時間到自動發出
    ------------------------------------------------------------------
    constant serve_delay : integer := 60;   -- 發球前等待的畫面數 (60 約 1 秒)
    constant serve_y_ofs : integer := (paddle_height - ball_size)/2;  -- 球對齊板子中央
    signal   serve_cnt   : integer range 0 to serve_delay-1 := 0;

    ------------------------------------------------------------------
    -- 螢幕上的分數：3x5 點陣數字，每一點放大成 16x16 像素 (數字大小 48x80)
    ------------------------------------------------------------------
    constant score_dot     : integer := 16;   -- 放大倍率，請維持 2 的次方
    constant score_width   : integer := 3*score_dot;
    constant score_height  : integer := 5*score_dot;
    constant score_y       : integer := (field_top - line_height - score_height)/2;  -- 在計分列中垂直置中
    constant score_gap     : integer := 60;   -- 分數離中線的距離
    constant score_left_x  : integer := h_display/2 - score_gap - score_width;
    constant score_right_x : integer := h_display/2 + score_gap;

    -- 每個數字 15 點，由左到右、由上到下，每 3 點為一列
    type digit_rom_t is array (0 to 9) of STD_LOGIC_VECTOR(0 to 14);
    constant digit_rom : digit_rom_t := (
        0 => "111" & "101" & "101" & "101" & "111",
        1 => "010" & "110" & "010" & "010" & "111",
        2 => "111" & "001" & "111" & "100" & "111",
        3 => "111" & "001" & "111" & "001" & "111",
        4 => "101" & "101" & "111" & "001" & "001",
        5 => "111" & "100" & "111" & "001" & "111",
        6 => "111" & "100" & "111" & "101" & "111",
        7 => "111" & "001" & "001" & "001" & "001",
        8 => "111" & "101" & "111" & "101" & "111",
        9 => "111" & "101" & "111" & "001" & "111"
    );

    signal score_on : STD_LOGIC := '0';  -- 目前像素是否落在分數的筆畫上

    ------------------------------------------------------------------
    -- 獲勝文字「左邊獲勝 / 右邊獲勝」：64x64 點陣字，放大 2 倍 (每字 128x128)
    ------------------------------------------------------------------
    constant win_dot    : integer := 2;                 -- 放大倍率，請維持 2 的次方
    constant win_size   : integer := 64*win_dot;        -- 一個字的寬與高
    constant win_width  : integer := 4*win_size;        -- 共 4 個字
    constant win_x      : integer := (h_display - win_width)/2;   -- 水平置中
    constant win_y      : integer := field_top + (field_height - win_size)/2;  -- 球場中垂直置中

    -- 依序為 左、右、邊、獲、勝，每字 64 列 (共 320 列)，每列 64 點 (最左邊是第 0 點)
    type win_rom_t is array (0 to 319) of STD_LOGIC_VECTOR(0 to 63);
    constant win_rom : win_rom_t := (
        -- 左
        x"0000000000000000", x"0000000000000000", x"0000000000000000", x"0000000000000000",
        x"000000F800000000", x"000001F800000000", x"000001F800000000", x"000001F800000000",
        x"000001F800000000", x"000001F800000000", x"000001F800000000", x"000003F000000000",
        x"000003F000000000", x"000003F000000000", x"000003F000000000", x"03FFFFFFFFFFFFC0",
        x"03FFFFFFFFFFFFC0", x"03FFFFFFFFFFFFC0", x"03FFFFFFFFFFFFC0", x"03FFFFFFFFFFFFC0",
        x"00000FC000000000", x"00000FC000000000", x"00000FC000000000", x"00000F8000000000",
        x"00001F8000000000", x"00001F8000000000", x"00001F8000000000", x"00003F0000000000",
        x"00003F0000000000", x"00003F0000000000", x"00007E0000000000", x"00007FFFFFFFFF80",
        x"0000FDFFFFFFFF80", x"0000FDFFFFFFFF80", x"0001FDFFFFFFFF80", x"0001F9FFFFFFFF80",
        x"0001F8001F800000", x"0003F0001F800000", x"0003F0001F800000", x"0007E0001F800000",
        x"000FE0001F800000", x"000FC0001F800000", x"001FC0001F800000", x"001F80001F800000",
        x"003F80001F800000", x"007F00001F800000", x"007F00001F800000", x"00FE00001F800000",
        x"01FC00001F800000", x"03FC00001F800000", x"07F800001F800000", x"0FF000001F800000",
        x"0FE000001F800000", x"07C0FFFFFFFFFFE0", x"0380FFFFFFFFFFE0", x"0300FFFFFFFFFFE0",
        x"0000FFFFFFFFFFE0", x"0000FFFFFFFFFFE0", x"0000000000000000", x"0000000000000000",
        x"0000000000000000", x"0000000000000000", x"0000000000000000", x"0000000000000000",
        -- 右
        x"0000000000000000", x"0000000000000000", x"0000000000000000", x"0000003E00000000",
        x"0000003F00000000", x"0000007E00000000", x"0000007E00000000", x"0000007E00000000",
        x"0000007E00000000", x"000000FC00000000", x"000000FC00000000", x"000000FC00000000",
        x"000001F800000000", x"03FFFFFFFFFFFFC0", x"03FFFFFFFFFFFFC0", x"03FFFFFFFFFFFFC0",
        x"03FFFFFFFFFFFFC0", x"03FFFFFFFFFFFFC0", x"03FFFFFFFFFFFFC0", x"000007E000000000",
        x"00000FE000000000", x"00000FC000000000", x"00000FC000000000", x"00001FC000000000",
        x"00001F8000000000", x"00003F8000000000", x"00003F0000000000", x"00007F0000000000",
        x"00007E0000000000", x"0000FE0000000000", x"0001FC0000000000", x"0001FFFFFFFFFC00",
        x"0003FFFFFFFFFC00", x"0007FFFFFFFFFC00", x"000FFFFFFFFFFC00", x"000FFFFFFFFFFC00",
        x"001FFE000000FC00", x"003FFE000000FC00", x"007FBE000000FC00", x"00FF3E000000FC00",
        x"01FE3E000000FC00", x"03FC3E000000FC00", x"0FF83E000000FC00", x"0FF03E000000FC00",
        x"07E03E000000FC00", x"03C03E000000FC00", x"01803E000000FC00", x"01003E000000FC00",
        x"00003E000000FC00", x"00003E000000FC00", x"00003E000000FC00", x"00003FFFFFFFFC00",
        x"00003FFFFFFFFC00", x"00003FFFFFFFFC00", x"00003FFFFFFFFC00", x"00003FFFFFFFFC00",
        x"00003E000000FC00", x"00003E000000FC00", x"00003E000000FC00", x"0000000000000000",
        x"0000000000000000", x"0000000000000000", x"0000000000000000", x"0000000000000000",
        -- 邊
        x"0000000000000000", x"0000000000000000", x"0000000000000000", x"003000000FC00000",
        x"00F000001F800000", x"01F800001F800000", x"01FC00FFFFFFFC00", x"00FE00FFFFFFFC00",
        x"007F00FFFFFFFC00", x"003F00F800007C00", x"001F80F800007C00", x"001FC0FFFFFFFC00",
        x"000FC0FFFFFFFC00", x"000700F800007C00", x"000600F800007C00", x"000000F800007C00",
        x"000000FFFFFFFC00", x"07FFE0FFFFFFFC00", x"07FFF0FFFFFFFC00", x"07FFE0F800007C00",
        x"07FFE0FFFFFFFC00", x"07FFC0FFFFFFFC00", x"000FC0FFFFFFFC00", x"000F80000FC00000",
        x"001F00000FC00000", x"003F00000FC00000", x"003E0FFFFFFFFFC0", x"007C0FFFFFFFFFC0",
        x"00FC0FFFFFFFFFC0", x"00F80F80F81E07C0", x"01F00F81F81E07C0", x"03F0000FF01E07C0",
        x"0FFFE0FFC01FFF80", x"0FFFF7FF031FFF80", x"07FFE3FC0F8FFF80", x"07FFE1800F800000",
        x"03FFE0000FC00000", x"0003E7FFFFFFFFC0", x"0003E7FFFFFFFFC0", x"0007C7FFFFFFFFC0",
        x"0007C000F0000000", x"0007C001F0000000", x"000FC001FFFFF800", x"000F8003FFFFF800",
        x"000F8007FFFFF000", x"001F800FC001F000", x"001F803F8001F000", x"003FC0FF8001F000",
        x"003FE3FE0003E000", x"007FF3FC01FFE000", x"00FDF9F001FFC000", x"00FCFE8000FF8000",
        x"01F87FF0000000F0", x"03F83FFFFFFFFFF0", x"07F01FFFFFFFFFF0", x"0FE007FFFFFFFFE0",
        x"07C000FFFFFFFFE0", x"03800007FFFFFFC0", x"0100000000000000", x"0000000000000000",
        x"0000000000000000", x"0000000000000000", x"0000000000000000", x"0000000000000000",
        -- 獲
        x"0000000000000000", x"0000000000000000", x"0000000000000000", x"000000007C0F8000",
        x"004010007C0F8000", x"01E038007C0F8000", x"03F07E007C0F8000", x"03F87FFFFC0FFFF0",
        x"01FCFDFFFC0FFFF0", x"00FFF9FFFC0FFFF0", x"007FF9FFFC0FFFF0", x"003FF0007C0F8000",
        x"001FE0007C0F8000", x"001FC0047CCF8000", x"001FC00FFFEF8000", x"003FC00F83F00000",
        x"00FFE01F81F80000", x"01FFE03F00FC0000", x"03FFE07FFFFFFF80", x"07FBF0FFFFFFFF80",
        x"0FF1F0FFFFFFFF80", x"07E1F1FFFFFFFF80", x"07C1F3FE00F80000", x"0381FFFE00F80000",
        x"0300FFFFFFFFFF00", x"0000FBFFFFFFFF00", x"0001F9BFFFFFFF00", x"0001F83E00F80000",
        x"0003F83E00F80000", x"0003F83E00F80000", x"0007F83FFFFFFF00", x"000FF83FFFFFFF00",
        x"001FF83FFFFFFF00", x"001FFC3E00F80000", x"003FFC3E00F80000", x"007EFC3E00F80000",
        x"00FEFC3FFFFFFFC0", x"01FCFC3FFFFFFFC0", x"03F8FC3FFFFFFFC0", x"07F0F83FFFFFFFC0",
        x"07F0F83E00000000", x"07E0F80000000000", x"03C0F8FFFFFFFF00", x"0100F8FFFFFFFF80",
        x"0000F8FFFFFFFF80", x"0000F8FFFFFFFF00", x"0000F81F0000FE00", x"0000F83FC003FC00",
        x"0000F80FF00FF800", x"0001F807FC3FE000", x"0001F003FFFFC000", x"0001F000FFFF0000",
        x"0007F0007FFE0000", x"01FFF00FFFFFF000", x"01FFE3FFFFFFFFE0", x"01FFE7FFFE7FFFF0",
        x"00FFC7FFF00FFFE0", x"00FF03FF0000FFC0", x"000003E0000007C0", x"0000000000000000",
        x"0000000000000000", x"0000000000000000", x"0000000000000000", x"0000000000000000",
        -- 勝
        x"0000000000000000", x"0000000000000000", x"0000000000000000", x"0000000000F80000",
        x"0000000200F80800", x"0000000F00F81F00", x"00FFFF1F81F81F00", x"00FFFF0FC1F83F00",
        x"00FFFF07E1F07E00", x"00FFFF03F1F0FC00", x"00FFFF03F1F0FC00", x"00F03F01F1F1F800",
        x"00F03F00E1F1F000", x"00F03F0081F0E000", x"00F03F1FFFFFFF80", x"00F03F1FFFFFFF80",
        x"00F03F1FFFFFFF80", x"00F03F1FFFFFFF80", x"00F03F1FFFFFFF80", x"00FFFF0007C00000",
        x"00FFFF0007C00000", x"00FFFF000FC00000", x"00FFFF000F800000", x"00FFFF7FFFFFFFE0",
        x"00F03F7FFFFFFFE0", x"00F03F7FFFFFFFE0", x"00F03F7FFFFFFFE0", x"01F03F7FFFFFFFE0",
        x"01F03F00FC07E000", x"01F03F01FC03F000", x"01F03F03F801F800", x"01FFFF07F3E0FC00",
        x"01FFFF0FE3E07F00", x"01FFFF1FE3E03F80", x"01FFFF7FC3E01FE0", x"01FFFFFF07E00FF0",
        x"01F03FFE07E007E0", x"01F03FFFFFFFFFC0", x"01F03F77FFFFFEC0", x"01F03F27FFFFFE00",
        x"01F03F07FFFFFE00", x"01F03F07FFFFFC00", x"01F03F000FC07C00", x"01F03F000F807C00",
        x"01F03F000F807C00", x"01E03F001F807C00", x"03E03F001F007C00", x"03E03F003F007C00",
        x"03E03F007F007C00", x"03E03F007E00FC00", x"03E03F00FC00FC00", x"03E03F03FC00FC00",
        x"07C03F07F800F800", x"07C03F1FF001F800", x"07C7FE7FE0FFF800", x"0FC3FE7FC07FF800",
        x"0F83FE3F807FF000", x"0783FC1E007FE000", x"0183F018007F0000", x"0000000000000000",
        x"0000000000000000", x"0000000000000000", x"0000000000000000", x"0000000000000000"
    );

    signal win_first : integer range 0 to 1;     -- 第一個字：0 = 左, 1 = 右
    signal win_on    : STD_LOGIC := '0';         -- 目前像素是否落在獲勝文字的筆畫上

    ------------------------------------------------------------------
    -- 每個畫面 (frame) 結束時產生一次脈波，遊戲邏輯以此更新
    ------------------------------------------------------------------
    signal frame_tick : STD_LOGIC := '0';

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
    -- Process 3：水平同步信號 o_hsync 正極性
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            o_hsync <= '0';
        elsif rising_edge(i_clk) then
            if pixel_en = '1' then
                if (h_count >= h_display + h_fp) and
                   (h_count <  h_display + h_fp + h_sync) then
                    o_hsync <= '1';
                else
                    o_hsync <= '0';
                end if;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 4：垂直同步信號 o_vsync 正極性
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            o_vsync <= '0';
        elsif rising_edge(i_clk) then
            if pixel_en = '1' then
                if (v_count >= v_display + v_fp) and
                   (v_count <  v_display + v_fp + v_sync) then
                    o_vsync <= '1';
                else
                    o_vsync <= '0';
                end if;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 5：frame_tick - 每個畫面最後一個像素產生一次脈波
    -- 遊戲邏輯 (板子移動、球的運動) 都在這個脈波觸發時更新一次，
    -- 也就是每秒更新約 60 次
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            frame_tick <= '0';
        elsif rising_edge(i_clk) then
            if (pixel_en = '1') and (h_count = h_total-1) and (v_count = v_total-1) then
                frame_tick <= '1';
            else
                frame_tick <= '0';
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 6：左邊板子移動
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            paddle_left_y <= field_top + (field_height-paddle_height)/2;
        elsif rising_edge(i_clk) then
            if (frame_tick = '1') and (game_over = '0') then
                if i_left_up = '1' then
                    if paddle_left_y >= field_top + paddle_speed then
                        paddle_left_y <= paddle_left_y - paddle_speed;
                    else
                        paddle_left_y <= field_top;
                    end if;
                elsif i_left_down = '1' then
                    if paddle_left_y <= v_display-paddle_height-paddle_speed then
                        paddle_left_y <= paddle_left_y + paddle_speed;
                    else
                        paddle_left_y <= v_display-paddle_height;
                    end if;
                end if;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 7：右邊板子移動
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            paddle_right_y <= field_top + (field_height-paddle_height)/2;
        elsif rising_edge(i_clk) then
            if (frame_tick = '1') and (game_over = '0') then
                if i_right_up = '1' then
                    if paddle_right_y >= field_top + paddle_speed then
                        paddle_right_y <= paddle_right_y - paddle_speed;
                    else
                        paddle_right_y <= field_top;
                    end if;
                elsif i_right_down = '1' then
                    if paddle_right_y <= v_display-paddle_height-paddle_speed then
                        paddle_right_y <= paddle_right_y + paddle_speed;
                    else
                        paddle_right_y <= v_display-paddle_height;
                    end if;
                end if;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 8- 算出球的下一步位置與撞板旗標
    ------------------------------------------------------------------
    process(ball_x, ball_y, ball_dx, ball_dy, paddle_left_y, paddle_right_y)
    begin
        next_ball_x <= ball_x + ball_dx;
        next_ball_y <= ball_y + ball_dy;

        if (ball_dx < 0) and (ball_x + ball_dx <= left_paddle_x + paddle_width) and
           (ball_x + ball_dx >= left_paddle_x) and
           (ball_y + ball_size >= paddle_left_y) and
           (ball_y <= paddle_left_y + paddle_height) then
            hit_left_paddle <= '1';
        else
            hit_left_paddle <= '0';
        end if;

        if (ball_dx > 0) and (ball_x + ball_dx + ball_size >= right_paddle_x) and
           (ball_x + ball_dx + ball_size <= right_paddle_x + paddle_width) and
           (ball_y + ball_size >= paddle_right_y) and
           (ball_y <= paddle_right_y + paddle_height) then
            hit_right_paddle <= '1';
        else
            hit_right_paddle <= '0';
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 9：FSM 狀態暫存器 - 只負責決定下一個狀態，不碰任何變數
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            ball_state <= S_PLAY;
        elsif rising_edge(i_clk) then
            if frame_tick = '1' then
                case ball_state is

                    when S_PLAY =>
                        if hit_left_paddle = '1' then
                            ball_state <= S_PLAY;              -- 撞到左板，繼續比賽
                        elsif next_ball_x <= 0 then
                            ball_state <= S_SCORE_RIGHT;        -- 沒接到，右邊得分
                        elsif hit_right_paddle = '1' then
                            ball_state <= S_PLAY;               -- 撞到右板，繼續比賽
                        elsif next_ball_x >= h_display - ball_size then
                            ball_state <= S_SCORE_LEFT;         -- 沒接到，左邊得分
                        else
                            ball_state <= S_PLAY;               -- 正常移動中
                        end if;

                    when S_SCORE_LEFT =>
                        if score_left + 1 >= 9 then
                            ball_state <= S_GAME_OVER;
                        else
                            ball_state <= S_SERVE_LEFT;       -- 贏家發球
                        end if;

                    when S_SCORE_RIGHT =>
                        if score_right + 1 >= 9 then
                            ball_state <= S_GAME_OVER;
                        else
                            ball_state <= S_SERVE_RIGHT;       -- 贏家發球
                        end if;

                    when S_SERVE_LEFT | S_SERVE_RIGHT =>
                        if serve_cnt = serve_delay - 1 then
                            ball_state <= S_PLAY;               -- 時間到，球發出
                        end if;

                    when S_GAME_OVER =>
                        ball_state <= S_GAME_OVER;              -- 凍結，直到 i_rst

                end case;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 10：ball_x - 只負責更新球的水平位置
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            ball_x <= h_display/2 - ball_size/2;
        elsif rising_edge(i_clk) then
            if frame_tick = '1' then
                case ball_state is
                    when S_PLAY =>
                        if hit_left_paddle = '1' then
                            ball_x <= left_paddle_x + paddle_width;
                        elsif hit_right_paddle = '1' then
                            ball_x <= right_paddle_x - ball_size;
                        elsif (next_ball_x > 0) and (next_ball_x < h_display - ball_size) then
                            ball_x <= next_ball_x;
                        end if;
                        -- 若飛出邊界(即將得分)，這裡先不動，下個 frame_tick
                        -- 進入 S_SCORE_LEFT/RIGHT 後會移到發球方的板子前
                    when S_SCORE_LEFT | S_SERVE_LEFT =>
                        ball_x <= left_paddle_x + paddle_width;   -- 左邊發球
                    when S_SCORE_RIGHT | S_SERVE_RIGHT =>
                        ball_x <= right_paddle_x - ball_size;     -- 右邊發球
                    when S_GAME_OVER =>
                        null;  -- 保持不動
                end case;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 11：ball_y - 只負責更新球的垂直位置
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            ball_y <= field_top + field_height/2 - ball_size/2;
        elsif rising_edge(i_clk) then
            if frame_tick = '1' then
                case ball_state is
                    when S_PLAY =>
                        if next_ball_y <= field_top then
                            ball_y <= field_top;
                        elsif next_ball_y >= v_display - ball_size then
                            ball_y <= v_display - ball_size;
                        else
                            ball_y <= next_ball_y;
                        end if;
                    when S_SCORE_LEFT | S_SERVE_LEFT =>
                        ball_y <= paddle_left_y + serve_y_ofs;    -- 跟著左板移動
                    when S_SCORE_RIGHT | S_SERVE_RIGHT =>
                        ball_y <= paddle_right_y + serve_y_ofs;   -- 跟著右板移動
                    when S_GAME_OVER =>
                        null;  -- 保持不動
                end case;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 12：ball_dx - 只負責更新球的水平速度(方向)
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            ball_dx <= ball_speed;
        elsif rising_edge(i_clk) then
            if frame_tick = '1' then
                case ball_state is
                    when S_PLAY =>
                        if hit_left_paddle = '1' then
                            ball_dx <= ball_speed;   -- 撞左板，反彈往右
                        elsif hit_right_paddle = '1' then
                            ball_dx <= -ball_speed;  -- 撞右板，反彈往左
                        end if;
                        -- 其餘情況(正常移動中)維持原方向
                    when S_SCORE_LEFT =>
                        ball_dx <= ball_speed;   -- 左邊發球，往右飛
                    when S_SCORE_RIGHT =>
                        ball_dx <= -ball_speed;  -- 右邊發球，往左飛
                    when S_SERVE_LEFT | S_SERVE_RIGHT | S_GAME_OVER =>
                        null;
                end case;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 13：ball_dy - 只負責更新球的垂直速度(方向)
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            ball_dy <= ball_speed;
        elsif rising_edge(i_clk) then
            if frame_tick = '1' then
                case ball_state is
                    when S_PLAY =>
                        if (next_ball_y <= field_top) or (next_ball_y >= v_display - ball_size) then
                            ball_dy <= -ball_dy;   -- 碰到球場上下邊界，反彈
                        end if;
                    when others =>
                        null;  -- 得分/發球/結束狀態時垂直方向不變
                end case;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 14：score_left - 只負責左邊玩家的分數
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            score_left <= 0;
        elsif rising_edge(i_clk) then
            if (frame_tick = '1') and (ball_state = S_SCORE_LEFT) and (score_left < 9) then
                score_left <= score_left + 1;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 15：score_right - 只負責右邊玩家的分數
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            score_right <= 0;
        elsif rising_edge(i_clk) then
            if (frame_tick = '1') and (ball_state = S_SCORE_RIGHT) and (score_right < 9) then
                score_right <= score_right + 1;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 16：game_over - 只負責記錄遊戲是否已經結束
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            game_over <= '0';
        elsif rising_edge(i_clk) then
            if frame_tick = '1' then
                if (ball_state = S_SCORE_LEFT  and score_left  + 1 >= 9) or
                   (ball_state = S_SCORE_RIGHT and score_right + 1 >= 9) then
                    game_over <= '1';
                end if;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 17：分數輸出 
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            o_score_left  <= "0000";
            o_score_right <= "0000";
        elsif rising_edge(i_clk) then
            o_score_left  <= STD_LOGIC_VECTOR(TO_UNSIGNED(score_left,  4));
            o_score_right <= STD_LOGIC_VECTOR(TO_UNSIGNED(score_right, 4));
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 18：serve_cnt - 只負責發球前的倒數
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            serve_cnt <= 0;
        elsif rising_edge(i_clk) then
            if frame_tick = '1' then
                if ((ball_state = S_SERVE_LEFT) or (ball_state = S_SERVE_RIGHT)) and
                   (serve_cnt < serve_delay - 1) then
                    serve_cnt <= serve_cnt + 1;
                else
                    serve_cnt <= 0;
                end if;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 19：score_on - 判斷目前像素是否在分數的筆畫上
    -- 先存進暫存器再給 Process 21 用，縮短組合邏輯路徑。
    -- pixel_en 至少間隔 2 個 i_clk，所以多這一拍不會讓畫面偏移。
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            score_on <= '0';
        elsif rising_edge(i_clk) then
            score_on <= '0';
            if (v_count >= score_y) and (v_count < score_y + score_height) then
                if (h_count >= score_left_x) and (h_count < score_left_x + score_width) then
                    score_on <= digit_rom(score_left)(
                        ((v_count - score_y)/score_dot)*3 + (h_count - score_left_x)/score_dot);
                elsif (h_count >= score_right_x) and (h_count < score_right_x + score_width) then
                    score_on <= digit_rom(score_right)(
                        ((v_count - score_y)/score_dot)*3 + (h_count - score_right_x)/score_dot);
                end if;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 20：win_on - 判斷目前像素是否在獲勝文字的筆畫上
    ------------------------------------------------------------------
    win_first <= 0 when score_left = 9 else 1;

    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            win_on <= '0';
        elsif rising_edge(i_clk) then
            win_on <= '0';
            if (v_count >= win_y) and (v_count < win_y + win_size) and
               (h_count >= win_x) and (h_count < win_x + win_width) then
                if h_count < win_x + win_size then
                    -- 第 1 個字：左 或 右
                    win_on <= win_rom(win_first*64 + (v_count - win_y)/win_dot)(
                        (h_count - win_x)/win_dot);
                else
                    -- 第 2~4 個字：邊、獲、勝
                    win_on <= win_rom(((h_count - win_x)/win_size + 1)*64 + (v_count - win_y)/win_dot)(
                        ((h_count - win_x)/win_dot) mod 64);
                end if;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 21：畫面顏色輸出 (計分列 / 板子 / 球 / 中線 / 背景 / 獲勝文字)
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            o_red   <= "0000";
            o_green <= "0000";
            o_blue  <= "0000";
        elsif rising_edge(i_clk) then
            if pixel_en = '1' then
                if (h_count < h_display) and (v_count < v_display) then

                    if v_count < field_top then
                        -- 計分列：黑底白字，最下方是分隔線
                        if v_count >= field_top - line_height then
                            -- 分隔線：灰色
                            o_red <= "0111"; o_green <= "0111"; o_blue <= "0111";
                        elsif score_on = '1' then
                            -- 分數：白色
                            o_red <= "1111"; o_green <= "1111"; o_blue <= "1111";
                        else
                            o_red <= "0000"; o_green <= "0000"; o_blue <= "0000";
                        end if;

                    elsif game_over = '1' then
                        -- 遊戲結束：球場中央顯示哪邊獲勝 (需要 i_rst 才能重新開始)
                        if win_on = '1' then
                            -- 獲勝文字：黃色
                            o_red <= "1111"; o_green <= "1111"; o_blue <= "0000";
                        else
                            -- 背景：深藍色
                            o_red <= "0000"; o_green <= "0000"; o_blue <= "0010";
                        end if;

                    elsif (h_count >= left_paddle_x) and
                       (h_count <  left_paddle_x + paddle_width) and
                       (v_count >= paddle_left_y) and
                       (v_count <  paddle_left_y + paddle_height) then
                        -- 左邊板子：白色
                        o_red <= "1111"; o_green <= "1111"; o_blue <= "1111";

                    elsif (h_count >= right_paddle_x) and
                          (h_count <  right_paddle_x + paddle_width) and
                          (v_count >= paddle_right_y) and
                          (v_count <  paddle_right_y + paddle_height) then
                        -- 右邊板子：白色
                        o_red <= "1111"; o_green <= "1111"; o_blue <= "1111";

                    elsif (h_count >= ball_x) and (h_count < ball_x + ball_size) and
                          (v_count >= ball_y) and (v_count < ball_y + ball_size) then
                        -- 球：黃色
                        o_red <= "1111"; o_green <= "1111"; o_blue <= "0000";

                    elsif (h_count >= h_display/2 - 2) and (h_count < h_display/2 + 2) and
                          (((v_count - field_top) mod 40) < 20) then
                        -- 中線：虛線灰色
                        o_red <= "0111"; o_green <= "0111"; o_blue <= "0111";

                    else
                        -- 背景：深藍色
                        o_red <= "0000"; o_green <= "0000"; o_blue <= "0010";
                    end if;

                else
                    -- 消隱區間：黑色
                    o_red   <= "0000";
                    o_green <= "0000";
                    o_blue  <= "0000";
                end if;
            end if;
        end if;
    end process;

end Behavioral;
