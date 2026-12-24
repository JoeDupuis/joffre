module SignInLinksHelper
  def sign_in_qr(link)
    RQRCode::QRCode.new(link, level: :m).as_svg(viewbox: true, use_path: true, offset: 4, module_size: 1, color: "17282b", fill: "ffffff").html_safe
  end
end
