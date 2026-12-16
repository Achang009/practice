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

    -- 水平時序參數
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
    signal acc      : unsigned(acc_width-1 downto 0) := (others => '0');
    signal pixel_en : STD_LOGIC := '0';
    signal h_count : integer range 0 to h_total-1 := 0;
    signal v_count : integer range 0 to v_total-1 := 0;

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
    -- Process 5：紅色輸出 o_red 
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            o_red <= "0000";
        elsif rising_edge(i_clk) then
            if pixel_en = '1' then
                if (h_count < h_display) and (v_count < v_display) then
                    o_red <= "1111";
                else
                    o_red <= "0000";
                end if;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 6：綠色輸出 o_green
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            o_green <= "0000";
        elsif rising_edge(i_clk) then
            if pixel_en = '1' then
                if (h_count < h_display) and (v_count < v_display) then
                    o_green <= "0000";
                else
                    o_green <= "0000";
                end if;
            end if;
        end if;
    end process;

    ------------------------------------------------------------------
    -- Process 7：藍色輸出 o_blue
    ------------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            o_blue <= "0000";
        elsif rising_edge(i_clk) then
            if pixel_en = '1' then
                if (h_count < h_display) and (v_count < v_display) then
                    o_blue <= "0000";
                else
                    o_blue <= "0000";
                end if;
            end if;
        end if;
    end process;

end Behavioral;
