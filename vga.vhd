library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity vga_controller is
    Port ( 
        i_clk     : in  STD_LOGIC;                      -- 系統時鐘輸入 (50MHz)
        i_rst     : in  STD_LOGIC;                      -- 非同步重置輸入
        o_hsync   : out STD_LOGIC;                      
        o_vsync   : out STD_LOGIC;                      
        o_red     : out STD_LOGIC_VECTOR (3 downto 0);  
        o_green   : out STD_LOGIC_VECTOR (3 downto 0);  
        o_blue    : out STD_LOGIC_VECTOR (3 downto 0)   
    );
end vga_controller;

architecture Behavioral of vga_controller is

    -- =========================================================================
    -- VGA 800x600 @ 60Hz 參數定義
    -- =========================================================================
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

    signal h_cnt    : integer range 0 to h_total - 1 := 0;
    signal v_cnt    : integer range 0 to v_total - 1 := 0;

begin

    -- [水平計數器]
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            h_cnt <= 0;
        elsif rising_edge(i_clk) then
            if h_cnt = h_total - 1 then
                h_cnt <= 0;
            else
                h_cnt <= h_cnt + 1;
            end if;
        end if;
    end process;

    -- [垂直計數器]
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            v_cnt <= 0;
        elsif rising_edge(i_clk) then
            if h_cnt = h_total - 1 then
                if v_cnt = v_total - 1 then
                    v_cnt <= 0;
                else
                    v_cnt <= v_cnt + 1;
                end if;
            end if;
        end if;
    end process;

    -- [水平同步訊號] (Active High for 800x600@60Hz)
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            o_hsync <= '0';  
        elsif rising_edge(i_clk) then
            if (h_cnt >= h_display + h_fp) and (h_cnt < h_display + h_fp + h_sync) then
                o_hsync <= '1'; -- 60Hz 標準為正極性
            else
                o_hsync <= '0';
            end if;
        end if;
    end process;

    -- [垂直同步訊號] (Active High for 800x600@60Hz)
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            o_vsync <= '0';  
        elsif rising_edge(i_clk) then
            if (v_cnt >= v_display + v_fp) and (v_cnt < v_display + v_fp + v_sync) then
                o_vsync <= '1'; -- 60Hz 標準為正極性
            else
                o_vsync <= '0';
            end if;
        end if;
    end process;

    -- ... 繪圖邏輯保持不變 ...
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            o_red <= "0000"; o_blue <= "0000";
        elsif rising_edge(i_clk) then
            if (h_cnt < h_display and v_cnt < v_display) then
                if (h_cnt < 200 and v_cnt < 200) then
                    o_red <= "1111"; o_blue <= "0000";
                else
                    o_red <= "0000"; o_blue <= "1111";
                end if;
            else
                o_red <= "0000"; o_blue <= "0000";
            end if;
        end if;
    end process;

end Behavioral;
