class_name HandPose
extends RefCounted
## 手部/手臂姿态纯定义（设计稿 docs/superpowers/specs/2026-11-12-avatar-hand-animation-design.svg）。
## 方向为"角色局部"：+Z=角色面向（朝桌心）、+X=右臂侧、-Y=下。机器人/视口侧再按各自朝向旋转。
## curl/thumb：手指弯曲度 0..1（0=张开，1=握拳压牌）。

const DEFS := {
	"idle": {"upper": Vector3(0.15, -1.0, 0.08), "fore": Vector3(0.05, -1.0, 0.10), "hand_deg": Vector3(0, 0, 0), "curl": 0.38, "thumb": 0.38},
	"reach": {"upper": Vector3(0.55, -0.25, 1.0), "fore": Vector3(0.30, -0.05, 1.0), "hand_deg": Vector3(-60, 0, 0), "curl": 0.10, "thumb": 0.10},
	"grasp": {"upper": Vector3(0.55, -0.25, 1.0), "fore": Vector3(0.30, -0.05, 1.0), "hand_deg": Vector3(-60, 0, 0), "curl": 0.85, "thumb": 0.80},
	"lift": {"upper": Vector3(0.45, 0.05, 0.9), "fore": Vector3(0.10, 0.55, 0.85), "hand_deg": Vector3(-40, 0, 0), "curl": 0.80, "thumb": 0.75},
	"hold": {"upper": Vector3(0.45, 0.05, 0.9), "fore": Vector3(0.10, 0.50, 0.85), "hand_deg": Vector3(-40, 0, 0), "curl": 0.80, "thumb": 0.75},
	"peek": {"upper": Vector3(0.35, 0.10, 0.85), "fore": Vector3(-0.05, 0.95, 0.55), "hand_deg": Vector3(-25, 0, 0), "curl": 0.78, "thumb": 0.75},
	"place": {"upper": Vector3(0.55, -0.35, 1.0), "fore": Vector3(0.25, -0.35, 1.0), "hand_deg": Vector3(-30, 0, 0), "curl": 0.55, "thumb": 0.40},
	"release": {"upper": Vector3(0.55, -0.45, 0.9), "fore": Vector3(0.20, -0.55, 0.9), "hand_deg": Vector3(-10, 0, 0), "curl": 0.10, "thumb": 0.10},
	"item": {"upper": Vector3(0.55, -0.15, 0.85), "fore": Vector3(0.10, 0.35, 0.9), "hand_deg": Vector3(-90, 0, 0), "curl": 0.15, "thumb": 0.15},
}

static func def_for(state: String) -> Dictionary:
	return DEFS.get(state, DEFS["idle"])
