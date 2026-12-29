import express from 'express';
import { changeUserRole } from '../controllers/admin.controller.js';
import { checkRole, verifyToken } from '../middlewares/authMiddleware.js';
import {
  getAllRequests,
  approveRequest,
  rejectRequest,
} from "../controllers/admin.controller.js";

const router = express.Router();

// Admin route to change user role
router.put('/change/:id', verifyToken, checkRole('admin'), changeUserRole);
  
router.get("/", verifyToken, checkRole('admin'), getAllRequests);
router.post("/:id/approve", verifyToken, checkRole('admin'), approveRequest);
router.post("/:id/reject", verifyToken, checkRole('admin'), rejectRequest);

export default router;
