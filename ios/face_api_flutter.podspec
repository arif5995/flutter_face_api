Pod::Spec.new do |s|
  s.name             = 'face_api_flutter'
  s.version          = '0.2.0'
  s.summary          = 'Face detection via Apple Vision for face_api_flutter.'
  s.description      = 'iOS face detector (Apple Vision) used by face_api_flutter.'
  s.homepage         = 'https://github.com/arif5995/flutter_face_api'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'face_api_flutter' => 'noreply@example.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform         = :ios, '13.0'
  s.swift_version    = '5.0'
end
