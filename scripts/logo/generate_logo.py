import os
import subprocess

def create_svg(bg_color, fg_color, rx_val, is_rounded=True):
    # Determine the corner radius for the 512x512 background canvas
    # rx_val represents 12% rounded corners (~61px) or highly rounded (114px)
    rx_str = str(rx_val) if is_rounded else "0"
    
    svg_content = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">
  <!-- Brand Background -->
  <rect width="512" height="512" rx="{rx_str}" fill="{bg_color}" />
  
  <!-- Sales Bar Chart Columns -->
  <g fill="{fg_color}">
    <!-- Bar 1 (Short) -->
    <rect x="140" y="270" width="50" height="110" rx="25" />
    <!-- Bar 2 (Medium) -->
    <rect x="215" y="190" width="50" height="190" rx="25" />
    <!-- Bar 3 (Tall) -->
    <rect x="290" y="110" width="50" height="270" rx="25" />
  </g>
  
  <!-- A wider stroke in the background colour cuts a gap around the check mark -->
  <path d="M 235 320 L 320 370 L 420 160" fill="none" stroke="{bg_color}" stroke-width="74" stroke-linecap="round" stroke-linejoin="round" />
  
  <!-- Sweeping Accent Checkmark -->
  <path d="M 235 320 L 320 370 L 420 160" fill="none" stroke="{fg_color}" stroke-width="50" stroke-linecap="round" stroke-linejoin="round" />
</svg>"""
    return svg_content

def convert_svg_to_png(svg_path, png_path, width, height):
    try:
        subprocess.run([
            "rsvg-convert",
            "-w", str(width),
            "-h", str(height),
            svg_path,
            "-o", png_path
        ], check=True)
        print(f"Successfully generated {png_path} ({width}x{height})")
    except Exception as e:
        print(f"Error converting {svg_path} to {png_path}: {e}")

def main():
    # Paths below are relative to the repository root.
    os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    assets_dir = "assets/images"
    os.makedirs(assets_dir, exist_ok=True)
    
    # Brand colours
    accent_orange = "#DA7756"
    warm_white = "#F5F0E8"
    warm_black = "#1A1A1A"
    
    # Map definitions for our assets:
    # (output_png_name, bg_color, fg_color, rx_value, is_rounded, width, height)
    configs = [
        # Standard Brand Accent Logo (Rounded 12% corner radius = 61.44)
        ("logo.png", accent_orange, warm_white, 61, True, 600, 600),
        
        # Adaptive Brand Accent Logo (Rounded 22% corner radius = 114)
        ("logo-rounded.png", accent_orange, warm_white, 114, True, 556, 556),
        
        # Black Theme Accent Logo (Keep Orange background and White elements)
        ("logo-black.png", accent_orange, warm_white, 61, True, 600, 600),
        
        # Black Theme Adaptive Accent Logo (Keep Orange background and White elements)
        ("logo-black-rounded.png", accent_orange, warm_white, 114, True, 599, 599),
        
        # High Resolution Icon (Accent version)
        ("icon.png", accent_orange, warm_white, 114, True, 1024, 1024),
        
        # High Resolution Icon (Black version - Keep Orange background and White elements)
        ("icon-black.png", accent_orange, warm_white, 114, True, 1024, 1024),
    ]
    
    for filename, bg, fg, rx, rounded, w, h in configs:
        svg_content = create_svg(bg, fg, rx, rounded)
        temp_svg_path = f"assets/images/{filename.replace('.png', '.svg')}"
        
        with open(temp_svg_path, "w") as f:
            f.write(svg_content)
            
        png_path = os.path.join(assets_dir, filename)
        convert_svg_to_png(temp_svg_path, png_path, w, h)
        
        # Clean up the intermediate SVG file
        if os.path.exists(temp_svg_path):
            os.remove(temp_svg_path)

if __name__ == "__main__":
    main()
